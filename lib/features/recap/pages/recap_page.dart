import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/recap/providers/recap_controller.dart';

class RecapPage extends StatefulWidget {
  const RecapPage({super.key, required this.controller});

  final RecapController controller;

  @override
  State<RecapPage> createState() => _RecapPageState();
}

class _RecapPageState extends State<RecapPage> {
  @override
  void initState() {
    super.initState();
    widget.controller.init();
  }

  String _size(int bytes) {
    if (bytes <= 0) return '—';
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Scaffold(
      body: SafeArea(
        child: AnimatedBuilder(
          animation: widget.controller,
          builder: (BuildContext context, Widget? _) {
            final RecapController c = widget.controller;
            return ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 34),
              children: <Widget>[
                _Header(l: l),
                const SizedBox(height: 14),
                _quotaCard(p, l, c),
                const SizedBox(height: 14),
                _videoCard(p, l, c),
                const SizedBox(height: 14),
                _srtCard(p, l, c),
                const SizedBox(height: 14),
                _generateCard(p, l, c),
                if (c.error != null) ...<Widget>[
                  const SizedBox(height: 12),
                  _banner(c.error!, p, error: true),
                ],
                if (c.notice != null) ...<Widget>[
                  const SizedBox(height: 12),
                  _banner(c.notice!, p, error: false),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _quotaCard(NaraPalette p, L10n l, RecapController c) {
    final int remaining = c.quota.remaining(QuotaFeature.recap);
    return _Card(
      p: p,
      child: Row(
        children: <Widget>[
          Icon(Icons.bolt_rounded, size: 18, color: p.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${l.quotaTitle} — ${l.recap}: $remaining / ${c.quota.limit(QuotaFeature.recap)}',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _videoCard(NaraPalette p, L10n l, RecapController c) {
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _title(l, l.importVideo),
          const SizedBox(height: 6),
          Text(
            l.recapAudioNote,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 12,
              height: 1.6,
              color: p.muted,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: c.busy ? null : c.pickVideo,
                  icon: const Icon(Icons.movie_outlined, size: 18),
                  label: Text(
                    c.videoName ?? l.importVideo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (c.videoName != null) ...<Widget>[
                const SizedBox(width: 8),
                Text(
                  _size(c.videoSize),
                  style: TextStyle(fontSize: 11, color: p.muted),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _srtCard(NaraPalette p, L10n l, RecapController c) {
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _title(l, l.importSrt),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: c.busy ? null : c.importSrt,
                  icon: const Icon(Icons.subtitles_outlined, size: 18),
                  label: Text(
                    c.srtName ?? l.importSrt,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (c.cues.isNotEmpty) ...<Widget>[
                const SizedBox(width: 8),
                Text(
                  '${c.cues.length} cues',
                  style: TextStyle(fontSize: 11, color: p.muted),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${l.recapTarget}: ${c.targetSeconds.round()}s · ${l.cuesSelected}: ${c.selectedCount}',
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 12,
              color: p.muted,
            ),
          ),
          Slider(
            value: c.targetSeconds,
            min: 10,
            max: 180,
            divisions: 34,
            onChanged: c.busy ? null : c.setTargetSeconds,
          ),
          if (c.script.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.ink.withValues(alpha: 0.035),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                c.script,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: kMyanmarFont,
                  fontSize: 12.5,
                  height: 1.7,
                  color: p.ink,
                ),
              ),
            )
          else
            Text(
              l.noSrt,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 12,
                color: p.muted,
              ),
            ),
        ],
      ),
    );
  }

  Widget _generateCard(NaraPalette p, L10n l, RecapController c) {
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _title(l, l.generateRecap),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  onPressed: c.busy || c.selectedCount == 0
                      ? null
                      : c.generate,
                  icon: const Icon(Icons.movie_filter_rounded, size: 18),
                  label: Text(c.busy ? l.recapGenerating : l.generateRecap),
                ),
              ),
              if (c.output != null) ...<Widget>[
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  onPressed: c.playOutput,
                  icon: const Icon(Icons.play_arrow_rounded),
                ),
                IconButton.filledTonal(
                  onPressed: () async {
                    final List<String> paths = await c.saveOutput();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('${l.savedTo}: ${paths.join(', ')}'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.download_rounded),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l.recapHowItWorks,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 11.5,
              height: 1.6,
              color: p.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _title(L10n l, String text) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: l.isMyanmar ? kMyanmarFont : null,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _banner(String message, NaraPalette p, {required bool error}) {
    final Color bg =
        error ? p.goldSoft.withValues(alpha: 0.25) : p.teal.withValues(alpha: 0.12);
    final Color fg = error ? p.gold : p.teal;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: fg.withValues(alpha: 0.3)),
      ),
      child: Text(message, style: TextStyle(fontSize: 12.5, color: fg)),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.l});

  final L10n l;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Row(
      children: <Widget>[
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: <Color>[p.gold, p.teal]),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(Icons.movie_filter_rounded, color: p.onTeal),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l.recapTitle,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                l.recapSubtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 11,
                  color: p.muted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.p, required this.child});

  final NaraPalette p;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.ink.withValues(alpha: 0.06)),
      ),
      child: child,
    );
  }
}
