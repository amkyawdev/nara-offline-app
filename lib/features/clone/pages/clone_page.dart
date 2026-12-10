import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/quota/quota_service.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';
import 'package:nara_tts/features/clone/providers/clone_controller.dart';
import 'package:nara_tts/features/auth/providers/activation_controller.dart';
import 'package:nara_tts/features/payment/payment_page.dart';

class ClonePage extends StatefulWidget {
  const ClonePage({
    super.key,
    required this.controller,
    required this.activation,
  });

  final CloneController controller;
  final ActivationController activation;

  @override
  State<ClonePage> createState() => _ClonePageState();
}

class _ClonePageState extends State<ClonePage> {
  final TextEditingController _name = TextEditingController(text: 'My voice');
  final TextEditingController _text = TextEditingController(
    text: 'မင်္ဂလာပါ။ ဒီအသံက ကျွန်တော့်အသံပါ။',
  );

  @override
  void initState() {
    super.initState();
    widget.controller.init();
  }

  @override
  void dispose() {
    _name.dispose();
    _text.dispose();
    super.dispose();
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
            final CloneController c = widget.controller;
            return ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 34),
              children: <Widget>[
                _Header(l: l),
                const SizedBox(height: 14),
                _quotaCard(p, l, c),
                const SizedBox(height: 14),
                _modelCard(p, l, c),
                const SizedBox(height: 14),
                _referenceCard(p, l, c),
                const SizedBox(height: 14),
                _profilesCard(p, l, c),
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

  Widget _quotaCard(NaraPalette p, L10n l, CloneController c) {
    final int remaining = c.quota.remaining(QuotaFeature.clone);
    return _Card(
      p: p,
      child: Row(
        children: <Widget>[
          Icon(Icons.bolt_rounded, size: 18, color: p.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              c.quota.unlimited
                  ? '${l.quotaTitle} — ${l.premiumUnlimited}'
                  : '${l.quotaTitle} — ${l.clone}: $remaining / ${c.quota.limit(QuotaFeature.clone)}',
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
          ),
          if (remaining == 0)
            TextButton(
              onPressed: () => showPaymentDialog(
                context,
                widget.activation,
                message: l.quotaExhaustedBody,
              ),
              child: Text(l.paymentNow),
            ),
        ],
      ),
    );
  }

  Widget _modelCard(NaraPalette p, L10n l, CloneController c) {
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _title(l, l.cloneModelsTitle),
          const SizedBox(height: 6),
          Text(
            l.cloneModelsBody,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 12.5,
              height: 1.6,
              color: p.muted,
            ),
          ),
          const SizedBox(height: 10),
          if (c.modelsReady)
            Row(
              children: <Widget>[
                Icon(Icons.check_circle_rounded, size: 17, color: p.teal),
                const SizedBox(width: 6),
                Text(
                  l.cloneModelsReady,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: p.teal,
                  ),
                ),
              ],
            )
          else ...<Widget>[
            if (c.downloading) ...<Widget>[
              LinearProgressIndicator(
                value: c.downloadProgress == 0 ? null : c.downloadProgress,
                minHeight: 5,
                backgroundColor: p.ink.withValues(alpha: 0.08),
                color: p.teal,
              ),
              const SizedBox(height: 6),
              Text(
                '${c.downloadFile ?? ''} ${(c.downloadProgress * 100).toStringAsFixed(0)}% · '
                '${(c.downloadBytesDone / (1024 * 1024)).toStringAsFixed(1)} / '
                '${(c.downloadBytesTotal / (1024 * 1024)).toStringAsFixed(1)} MB'
                '${c.downloadSpeed > 0 ? ' · ${(c.downloadSpeed / (1024 * 1024)).toStringAsFixed(1)} MB/s' : ''}'
                '${c.downloadEtaSeconds > 0 ? ' · ~${c.downloadEtaSeconds}s' : ''}',
                style: TextStyle(fontSize: 11, color: p.muted),
              ),
              const SizedBox(height: 8),
            ],
            FilledButton.icon(
              onPressed: c.downloading ? null : c.downloadModels,
              icon: const Icon(Icons.download_rounded, size: 18),
              label: Text(l.downloadCloneModels),
            ),
          ],
        ],
      ),
    );
  }

  Widget _referenceCard(NaraPalette p, L10n l, CloneController c) {
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _title(l, l.pickReference),
          const SizedBox(height: 6),
          Text(
            l.cloneReferenceHint,
            style: TextStyle(
              fontFamily: l.isMyanmar ? kMyanmarFont : null,
              fontSize: 12,
              height: 1.6,
              color: p.muted,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _name,
            decoration: InputDecoration(
              labelText: 'Profile name',
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: c.busy ? null : c.pickReference,
                  icon: const Icon(Icons.audio_file_rounded, size: 18),
                  label: Text(
                    c.referenceName ?? l.pickReference,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: c.canEnroll ? () => c.enroll(name: _name.text) : null,
                child: Text(c.busy ? l.enrolling : l.enrollVoice),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: c.busy
                  ? null
                  : (c.recording ? c.stopRecording : c.startRecording),
              icon: Icon(
                c.recording ? Icons.stop_circle_rounded : Icons.mic_rounded,
                size: 18,
                color: c.recording ? p.gold : null,
              ),
              label: Text(
                c.recording
                    ? '${l.recordingReference} ${c.recordSeconds}s · ${l.stopRecording}'
                    : l.recordReference,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _profilesCard(NaraPalette p, L10n l, CloneController c) {
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _title(l, 'Saved profiles'),
          const SizedBox(height: 8),
          if (c.profiles.isEmpty)
            Text(
              l.noCloneProfiles,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 12,
                color: p.muted,
              ),
            )
          else
            Row(
              children: <Widget>[
                Expanded(
                  child: DropdownButton<String>(
                    value: c.selectedProfileId,
                    isExpanded: true,
                    items: c.profiles
                        .map((profile) => DropdownMenuItem<String>(
                              value: profile.id,
                              child: Text(profile.name),
                            ))
                        .toList(growable: false),
                    onChanged: c.busy
                        ? null
                        : (String? value) {
                            if (value != null) c.selectProfile(value);
                          },
                  ),
                ),
                IconButton(
                  onPressed: c.busy || c.selectedProfileId == null
                      ? null
                      : () => c.deleteProfile(c.selectedProfileId!),
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  tooltip: l.deleteProfile,
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _generateCard(NaraPalette p, L10n l, CloneController c) {
    return _Card(
      p: p,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _title(l, l.generateClone),
          const SizedBox(height: 8),
          TextField(
            controller: _text,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(
              hintText: l.cloneTextHint,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  onPressed: c.canGenerate ? () => c.generate(_text.text) : null,
                  icon: const Icon(Icons.record_voice_over_rounded, size: 18),
                  label: Text(c.busy ? l.generatingClone : l.generateClone),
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
                    final String path = await c.saveOutput();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('${l.savedTo}: $path')),
                    );
                  },
                  icon: const Icon(Icons.download_rounded),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l.cloneHowItWorks,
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
    final Color bg = error ? p.goldSoft.withValues(alpha: 0.25) : p.teal.withValues(alpha: 0.12);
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
            gradient: LinearGradient(colors: <Color>[p.teal, p.tealDeep]),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(Icons.record_voice_over_rounded, color: p.onTeal),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l.cloneTitle,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                l.cloneSubtitle,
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
