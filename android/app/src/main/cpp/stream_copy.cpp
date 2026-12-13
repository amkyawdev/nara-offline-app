// Lossless stream copy for the recap renderer.
//
// Cuts and concatenates ranges of an MP4 by copying encoded samples with
// AMediaExtractor/AMediaMuxer. Nothing is decoded or re-encoded, so the export
// runs at disk speed and keeps the original quality. Overlays (title,
// watermark, burned subtitles) and narration mixing are not possible here;
// those requests keep using the Media3 Transformer path.

#include <jni.h>

#include <android/log.h>
#include <fcntl.h>
#include <media/NdkMediaExtractor.h>
#include <media/NdkMediaFormat.h>
#include <media/NdkMediaMuxer.h>
#include <time.h>
#include <unistd.h>

#include <algorithm>
#include <cstdint>
#include <string>
#include <vector>

namespace {

constexpr const char* kTag = "NaraStreamCopy";
// Keyframes of 4K H.264 video rarely exceed a few MiB; the buffer grows on
// demand up to this ceiling.
constexpr size_t kInitialBuffer = 4u << 20;
constexpr size_t kMaxBuffer = 64u << 20;

void logError(const std::string& message) {
    __android_log_print(ANDROID_LOG_ERROR, kTag, "%s", message.c_str());
}

void throwIllegalState(JNIEnv* env, const std::string& message) {
    logError(message);
    jclass cls = env->FindClass("java/lang/IllegalStateException");
    if (cls != nullptr) {
        env->ThrowNew(cls, message.c_str());
        env->DeleteLocalRef(cls);
    }
}

int64_t nowMs() {
    timespec ts{};
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return static_cast<int64_t>(ts.tv_sec) * 1000 + ts.tv_nsec / 1000000;
}

/** Forwards integer percentages to a Kotlin sink, throttled. */
class ProgressSink {
public:
    ProgressSink(JNIEnv* env, jobject sink) : env_(env), sink_(sink) {
        if (sink_ == nullptr) {
            return;
        }
        jclass cls = env_->GetObjectClass(sink_);
        method_ = env_->GetMethodID(cls, "onProgress", "(I)V");
        env_->DeleteLocalRef(cls);
        if (method_ == nullptr) {
            env_->ExceptionClear();
        }
    }

    void report(int percent) {
        if (method_ == nullptr || sink_ == nullptr) {
            return;
        }
        const int clamped = std::clamp(percent, 0, 100);
        const int64_t now = nowMs();
        if (clamped < 100 && now - last_report_ms_ < 120) {
            return;
        }
        last_report_ms_ = now;
        env_->CallVoidMethod(sink_, method_, clamped);
        if (env_->ExceptionCheck()) {
            env_->ExceptionClear();
        }
    }

private:
    JNIEnv* env_;
    jobject sink_;
    jmethodID method_ = nullptr;
    int64_t last_report_ms_ = 0;
};

struct TrackSelection {
    int video = -1;
    int audio = -1;
    int muxer_video = -1;
    int muxer_audio = -1;
    int32_t width = 0;
    int32_t height = 0;
};

TrackSelection selectTracks(AMediaExtractor* extractor, AMediaMuxer* muxer) {
    TrackSelection selection;
    int64_t best_area = 0;
    const size_t count = AMediaExtractor_getTrackCount(extractor);
    for (size_t index = 0; index < count; ++index) {
        AMediaFormat* format = AMediaExtractor_getTrackFormat(extractor, index);
        if (format == nullptr) {
            continue;
        }
        const char* mime = nullptr;
        if (!AMediaFormat_getString(format, AMEDIAFORMAT_KEY_MIME, &mime) ||
            mime == nullptr) {
            AMediaFormat_delete(format);
            continue;
        }
        const std::string type(mime);
        if (type.rfind("video/", 0) == 0) {
            int32_t width = 0;
            int32_t height = 0;
            AMediaFormat_getInt32(format, AMEDIAFORMAT_KEY_WIDTH, &width);
            AMediaFormat_getInt32(format, AMEDIAFORMAT_KEY_HEIGHT, &height);
            const int64_t area = static_cast<int64_t>(width) * height;
            // Keep the largest video track; MP4s sometimes carry a thumbnail.
            if (selection.video < 0 || area > best_area) {
                best_area = area;
                selection.video = static_cast<int>(index);
                selection.width = width;
                selection.height = height;
            }
        } else if (selection.audio < 0 && type.rfind("audio/", 0) == 0) {
            selection.audio = static_cast<int>(index);
        }
        AMediaFormat_delete(format);
    }

    if (selection.video >= 0) {
        AMediaFormat* format =
            AMediaExtractor_getTrackFormat(extractor, selection.video);
        selection.muxer_video = static_cast<int>(AMediaMuxer_addTrack(muxer, format));
        AMediaFormat_delete(format);
    }
    if (selection.audio >= 0) {
        AMediaFormat* format =
            AMediaExtractor_getTrackFormat(extractor, selection.audio);
        selection.muxer_audio = static_cast<int>(AMediaMuxer_addTrack(muxer, format));
        AMediaFormat_delete(format);
    }
    return selection;
}

/** Reads the current sample into the buffer, growing it when the sample fills it. */
bool readSample(AMediaExtractor* extractor, std::vector<uint8_t>& buffer,
                size_t& size, std::string& error) {
    for (;;) {
        const ssize_t read =
            AMediaExtractor_readSampleData(extractor, buffer.data(), buffer.size());
        if (read < 0) {
            error = "cannot read the video sample";
            return false;
        }
        if (static_cast<size_t>(read) < buffer.size()) {
            size = static_cast<size_t>(read);
            return true;
        }
        if (buffer.size() >= kMaxBuffer) {
            error = "a video sample is larger than 64 MiB";
            return false;
        }
        buffer.resize(std::min(buffer.size() * 2, kMaxBuffer));
    }
}

int64_t firstPtsOfTrack(AMediaExtractor* extractor, int track) {
    if (track < 0) {
        return -1;
    }
    while (AMediaExtractor_advance(extractor)) {
        if (AMediaExtractor_getSampleTrackIndex(extractor) == track) {
            return AMediaExtractor_getSampleTime(extractor);
        }
    }
    return -1;
}

/** Copies the requested ranges; returns [durationMs, width, height, video, audio]. */
jlongArray copyRanges(JNIEnv* env, AMediaExtractor* extractor, AMediaMuxer* muxer,
                      jlongArray starts, jlongArray ends, jobject sink,
                      jint rotation) {
    const jsize range_count = env->GetArrayLength(starts);
    std::vector<jlong> start_values(range_count);
    std::vector<jlong> end_values(range_count);
    env->GetLongArrayRegion(starts, 0, range_count, start_values.data());
    env->GetLongArrayRegion(ends, 0, range_count, end_values.data());

    if (rotation != 0) {
        AMediaMuxer_setOrientationHint(muxer, rotation);
    }

    const TrackSelection tracks = selectTracks(extractor, muxer);
    if (tracks.video < 0 && tracks.audio < 0) {
        throwIllegalState(env, "the input has no audio or video track");
        return nullptr;
    }
    if (AMediaMuxer_start(muxer) != AMEDIA_OK) {
        throwIllegalState(env, "cannot start the MP4 muxer");
        return nullptr;
    }

    ProgressSink progress(env, sink);
    std::vector<uint8_t> buffer(kInitialBuffer);
    int64_t output_base_us = 0;
    int64_t video_samples = 0;
    int64_t audio_samples = 0;
    int64_t target_us = 0;
    for (jsize index = 0; index < range_count; ++index) {
        target_us += std::max<jlong>(0, end_values[index] - start_values[index]) * 1000;
    }
    int64_t source_done_us = 0;

    for (jsize index = 0; index < range_count; ++index) {
        const int64_t start_us = start_values[index] * 1000;
        const int64_t end_us = end_values[index] * 1000;
        if (end_us <= start_us) {
            continue;
        }
        const int anchor = tracks.video >= 0 ? tracks.video : tracks.audio;
        if (AMediaExtractor_seekTo(extractor, start_us,
                                   AMEDIAEXTRACTOR_SEEK_PREVIOUS_SYNC) != AMEDIA_OK) {
            throwIllegalState(env, "cannot seek to the requested position");
            return nullptr;
        }
        // Video seeks land on the previous keyframe; the copy starts there so
        // the decoder never sees a partial GOP.
        const int64_t anchor_pts = firstPtsOfTrack(extractor, anchor);
        const int64_t shift_us = output_base_us - std::max<int64_t>(anchor_pts, 0);
        if (AMediaExtractor_seekTo(extractor, start_us,
                                   AMEDIAEXTRACTOR_SEEK_PREVIOUS_SYNC) != AMEDIA_OK) {
            throwIllegalState(env, "cannot seek to the requested position");
            return nullptr;
        }

        int64_t last_output_us = output_base_us;
        int64_t last_video_us = -1;
        int64_t last_audio_us = -1;
        const int64_t range_us = end_us - start_us;
        while (AMediaExtractor_advance(extractor)) {
            const int track = AMediaExtractor_getSampleTrackIndex(extractor);
            const int muxer_track = track == tracks.video ? tracks.muxer_video
                                   : track == tracks.audio ? tracks.muxer_audio
                                                           : -1;
            if (muxer_track < 0) {
                continue;
            }
            const int64_t pts_us = AMediaExtractor_getSampleTime(extractor);
            if (pts_us >= end_us) {
                if (track == tracks.video) {
                    break;
                }
                continue;
            }
            const uint32_t sample_flags = AMediaExtractor_getSampleFlags(extractor);
            size_t sample_size = 0;
            std::string error;
            if (!readSample(extractor, buffer, sample_size, error)) {
                throwIllegalState(env, error);
                return nullptr;
            }
            if (sample_size == 0) {
                continue;
            }
            int64_t& last_track_us = track == tracks.video ? last_video_us : last_audio_us;
            const int64_t output_us =
                std::max({output_base_us, pts_us + shift_us, last_track_us + 1});
            last_track_us = output_us;
            AMediaCodecBufferInfo info{};
            info.presentationTimeUs = output_us;
            info.offset = 0;
            info.size = static_cast<int32_t>(sample_size);
            info.flags =
                (sample_flags & AMEDIAEXTRACTOR_SAMPLE_FLAG_SYNC) != 0 ? 1 : 0;
            if (AMediaMuxer_writeSampleData(muxer, muxer_track, buffer.data(),
                                            &info) != AMEDIA_OK) {
                throwIllegalState(env, "cannot write a sample to the output");
                return nullptr;
            }
            last_output_us = std::max(last_output_us, output_us);
            if (track == tracks.video) {
                ++video_samples;
            } else {
                ++audio_samples;
            }
            const int64_t done = source_done_us + std::clamp<int64_t>(
                                                     pts_us - start_us, 0, range_us);
            if (target_us > 0) {
                progress.report(static_cast<int>(done * 100 / target_us));
            }
        }
        source_done_us += range_us;
        // Pre-roll frames make the segment longer than requested; keep the next
        // segment after everything written so far.
        output_base_us = std::max(output_base_us + range_us, last_output_us + 1000);
    }

    if (video_samples + audio_samples == 0) {
        throwIllegalState(env, "no samples were copied");
        return nullptr;
    }
    if (AMediaMuxer_stop(muxer) != AMEDIA_OK) {
        throwIllegalState(env, "cannot finish the output file");
        return nullptr;
    }
    progress.report(100);

    jlongArray result = env->NewLongArray(5);
    if (result == nullptr) {
        return nullptr;
    }
    const jlong values[5] = {
        output_base_us / 1000,
        tracks.width,
        tracks.height,
        video_samples,
        audio_samples,
    };
    env->SetLongArrayRegion(result, 0, 5, values);
    return result;
}

/** Owns the extractor, muxer and output descriptor for one export. */
class Session {
public:
    ~Session() {
        if (muxer_ != nullptr) {
            AMediaMuxer_delete(muxer_);
        }
        if (extractor_ != nullptr) {
            AMediaExtractor_delete(extractor_);
        }
        if (fd_ >= 0) {
            close(fd_);
        }
    }

    bool openPath(const std::string& input, const std::string& output) {
        extractor_ = AMediaExtractor_new();
        if (extractor_ == nullptr) {
            error_ = "cannot create the media extractor";
            return false;
        }
        if (AMediaExtractor_setDataSource(extractor_, input.c_str()) != AMEDIA_OK) {
            error_ = "cannot open the input video";
            return false;
        }
        return openOutput(output);
    }

    bool openFd(int input_fd, const std::string& output) {
        extractor_ = AMediaExtractor_new();
        if (extractor_ == nullptr) {
            error_ = "cannot create the media extractor";
            return false;
        }
        if (AMediaExtractor_setDataSourceFd(extractor_, input_fd, 0,
                                            INT64_MAX) != AMEDIA_OK) {
            error_ = "cannot open the input video";
            return false;
        }
        return openOutput(output);
    }

    AMediaExtractor* extractor() { return extractor_; }
    AMediaMuxer* muxer() { return muxer_; }
    const std::string& error() const { return error_; }

private:
    bool openOutput(const std::string& output) {
        fd_ = ::open(output.c_str(), O_CREAT | O_TRUNC | O_RDWR, 0644);
        if (fd_ < 0) {
            error_ = "cannot create the output file";
            return false;
        }
        muxer_ = AMediaMuxer_new(fd_, AMEDIAMUXER_OUTPUT_FORMAT_MPEG_4);
        if (muxer_ == nullptr) {
            error_ = "cannot create the MP4 muxer";
            return false;
        }
        return true;
    }

    AMediaExtractor* extractor_ = nullptr;
    AMediaMuxer* muxer_ = nullptr;
    int fd_ = -1;
    std::string error_;
};

std::string toString(JNIEnv* env, jstring value) {
    if (value == nullptr) {
        return std::string();
    }
    const char* chars = env->GetStringUTFChars(value, nullptr);
    std::string text = chars != nullptr ? chars : "";
    if (chars != nullptr) {
        env->ReleaseStringUTFChars(value, chars);
    }
    return text;
}

}  // namespace

extern "C" JNIEXPORT jlongArray JNICALL
Java_com_myanmar_tts_core_StreamCopyRenderer_nativeCopy(
    JNIEnv* env, jobject /*thiz*/, jstring input_path, jstring output_path,
    jlongArray starts, jlongArray ends, jobject progress_sink, jint rotation) {
    if (input_path == nullptr || output_path == nullptr || starts == nullptr ||
        ends == nullptr) {
        throwIllegalState(env, "stream copy needs an input, an output and ranges");
        return nullptr;
    }
    const jsize range_count = env->GetArrayLength(starts);
    if (range_count <= 0 || env->GetArrayLength(ends) != range_count) {
        throwIllegalState(env, "stream copy ranges are empty or mismatched");
        return nullptr;
    }
    Session session;
    if (!session.openPath(toString(env, input_path), toString(env, output_path))) {
        throwIllegalState(env, session.error());
        return nullptr;
    }
    return copyRanges(env, session.extractor(), session.muxer(), starts, ends,
                      progress_sink, rotation);
}

extern "C" JNIEXPORT jlongArray JNICALL
Java_com_myanmar_tts_core_StreamCopyRenderer_nativeCopyFd(
    JNIEnv* env, jobject /*thiz*/, jint input_fd, jstring output_path,
    jlongArray starts, jlongArray ends, jobject progress_sink, jint rotation) {
    if (input_fd < 0 || output_path == nullptr || starts == nullptr ||
        ends == nullptr) {
        throwIllegalState(env, "stream copy needs an input, an output and ranges");
        return nullptr;
    }
    const jsize range_count = env->GetArrayLength(starts);
    if (range_count <= 0 || env->GetArrayLength(ends) != range_count) {
        throwIllegalState(env, "stream copy ranges are empty or mismatched");
        return nullptr;
    }
    Session session;
    if (!session.openFd(input_fd, toString(env, output_path))) {
        throwIllegalState(env, session.error());
        return nullptr;
    }
    return copyRanges(env, session.extractor(), session.muxer(), starts, ends,
                      progress_sink, rotation);
}
