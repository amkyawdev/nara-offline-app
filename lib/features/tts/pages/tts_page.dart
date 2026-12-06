import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/features/tts/providers/tts_provider.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/shared/models/voices.dart';
import 'package:nara_tts/features/player/player_page.dart';
import 'package:nara_tts/features/voices/voice_page.dart';

/// The reading studio: type Burmese, pick a voice, listen offline.
class StudioScreen extends StatefulWidget {
  const StudioScreen({super.key});

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  final StudioController _controller = StudioController();
  final TextEditingController _textField = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_sync);
    _controller.initialise();
  }

  void _sync() {
    if (!mounted) return;
    final String? message = _controller.error ?? _controller.notice;
    if (message != null) {
      _controller.consumeNotice();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      });
    }
    if (_textField.text != _controller.text) {
      _textField.value = TextEditingValue(
        text: _controller.text,
        selection: TextSelection.collapsed(offset: _controller.text.length),
      );
    }
    setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_sync);
    _controller.dispose();
    _textField.dispose();
    super.dispose();
  }

  Future<void> _openVoices() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VoicesScreen(controller: _controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final StudioController controller = _controller;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: controller.initialising
                ? const _OpeningView()
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                    children: <Widget>[
                      _Header(
                        controller: controller,
                        onManageVoices: _openVoices,
                      ),
                      const SizedBox(height: 16),
                      if (!controller.hasVoice)
                        _NoVoiceCard(onManageVoices: _openVoices)
                      else ...<Widget>[
                        _EditorCard(
                          controller: controller,
                          textField: _textField,
                        ),
                        const SizedBox(height: 14),
                        _ControlsCard(controller: controller),
                        if (controller.planned.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 14),
                          _PlanCard(controller: controller),
                        ],
                      ],
                      const SizedBox(height: 22),
                      _Samples(controller: controller),
                      if (controller.history.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 22),
                        _History(controller: controller),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _OpeningView extends StatelessWidget {
  const _OpeningView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: kGold),
          ),
          SizedBox(height: 14),
          Text(
            'အသံစနစ် ဖွင့်နေသည်…',
            style: TextStyle(fontFamily: kMyanmarFont, color: kMuted),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.controller, required this.onManageVoices});

  final StudioController controller;
  final VoidCallback onManageVoices;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[kTealDeep, kTeal, Color(0xFF1B564C)],
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: kTealDeep.withValues(alpha: 0.28),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border.all(color: kGold, width: 1.4),
                  shape: BoxShape.circle,
                ),
                child: const Text(
                  'န',
                  style: TextStyle(
                    fontFamily: kMyanmarFont,
                    fontSize: 20,
                    color: kGold,
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: onManageVoices,
                tooltip: 'အသံများ စီမံရန်',
                icon: const Icon(Icons.tune_rounded, color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'နာရာ စကားပြော',
            style: TextStyle(
              fontFamily: kMyanmarFont,
              fontSize: 25,
              height: 1.5,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Nara Mini v1 · အော့ဖ်လိုင်း မြန်မာ အသံထွက်',
            style: TextStyle(
              fontSize: 12,
              letterSpacing: 0.2,
              color: Colors.white.withValues(alpha: 0.72),
            ),
          ),
          if (controller.installed.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final voice in controller.installed)
                  _VoiceChip(
                    label: voice.voice.name,
                    selected: controller.voice?.id == voice.voice.id,
                    onTap: () => controller.selectVoice(voice.voice),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _VoiceChip extends StatelessWidget {
  const _VoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? kGold.withValues(alpha: 0.22)
              : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: selected ? kGold : Colors.white.withValues(alpha: 0.14),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? kGold : Colors.white,
          ),
        ),
      ),
    );
  }
}

class _NoVoiceCard extends StatelessWidget {
  const _NoVoiceCard({required this.onManageVoices});

  final VoidCallback onManageVoices;

  @override
  Widget build(BuildContext context) {
    return _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Icon(Icons.record_voice_over_rounded, color: kGold, size: 30),
          const SizedBox(height: 12),
          const Text(
            'အသံဖိုင် မရှိသေးပါ',
            style: TextStyle(
              fontFamily: kMyanmarFont,
              fontSize: 19,
              fontWeight: FontWeight.w600,
              color: kInk,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Nara Mini v1 အသံတစ်ခုကို တစ်ကြိမ် ဒေါင်းလုပ်ပါ။ ပြီးပါက '
            'အင်တာနက် မလိုဘဲ အသံထွက်နိုင်ပါသည်။ အသံတစ်ခုလျှင် ၁၈၆ MB ခန့် ရှိပါသည်။',
            style: TextStyle(
              fontFamily: kMyanmarFont,
              fontSize: 14,
              height: 1.85,
              color: kMuted,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onManageVoices,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text('အသံ ရွေးချယ် ဒေါင်းလုပ်မည်'),
            style: FilledButton.styleFrom(
              backgroundColor: kTeal,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditorCard extends StatelessWidget {
  const _EditorCard({required this.controller, required this.textField});

  final StudioController controller;
  final TextEditingController textField;

  @override
  Widget build(BuildContext context) {
    return _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const _Pill(label: 'စာသား'),
              const Spacer(),
              Text(
                '${controller.text.length} လုံး',
                style: const TextStyle(fontSize: 12, color: kMuted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: textField,
            minLines: 4,
            maxLines: 8,
            style: kBurmeseBody.copyWith(fontSize: 19),
            cursorColor: kGold,
            onChanged: controller.setText,
            decoration: InputDecoration(
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
              hintText: 'ဖတ်ပြစေချင်တဲ့ စာသားကို ဒီမှာ ရိုက်ထည့်ပါ…',
              hintStyle: kBurmeseBody.copyWith(
                fontSize: 17,
                color: kMuted.withValues(alpha: 0.55),
              ),
            ),
          ),
          Divider(height: 20, color: kInk.withValues(alpha: 0.07)),
          Row(
            children: <Widget>[
              TextButton.icon(
                onPressed: controller.text.isEmpty
                    ? null
                    : () => Clipboard.setData(
                          ClipboardData(text: controller.text),
                        ),
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: const Text('ကူးယူ'),
              ),
              TextButton.icon(
                onPressed:
                    controller.text.isEmpty ? null : controller.clearText,
                icon: const Icon(Icons.close_rounded, size: 16),
                label: const Text('ရှင်းလင်း'),
              ),
              const Spacer(),
              Text(
                controller.voice?.name ?? '—',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: kMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ControlsCard extends StatelessWidget {
  const _ControlsCard({required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    final bool busy = controller.busy;
    final String playLabel = controller.rendering
        ? 'ဖိုင် ပြုလုပ်နေသည်…'
        : controller.speaking || controller.preparing
            ? 'ဖတ်ပြနေသည်…'
            : 'ဖတ်ပြမည်';
    return _CardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  onPressed: controller.canSpeak ? controller.play : null,
                  icon: Icon(
                    controller.speaking || controller.preparing
                        ? Icons.graphic_eq_rounded
                        : Icons.play_arrow_rounded,
                  ),
                  label: Text(
                    playLabel,
                    style: const TextStyle(
                      fontFamily: kMyanmarFont,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: kGold,
                    foregroundColor: kTealDeep,
                    disabledBackgroundColor: kGold.withValues(alpha: 0.35),
                    minimumSize: const Size.fromHeight(54),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 56,
                height: 54,
                child: OutlinedButton(
                  onPressed: busy ? controller.stop : null,
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    side: BorderSide(color: kInk.withValues(alpha: 0.12)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  child: const Icon(Icons.stop_rounded, size: 22),
                ),
              ),
            ],
          ),
          if (controller.speaking && controller.chunkTotal > 1) ...<Widget>[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (controller.chunkIndex + 1) / controller.chunkTotal,
                minHeight: 6,
                backgroundColor: kGoldSoft,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'အပိုင်း ${controller.chunkIndex + 1} / ${controller.chunkTotal}',
              style: const TextStyle(fontSize: 11.5, color: kMuted),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              const Text(
                'အမြန်နှုန်း',
                style: TextStyle(
                  fontFamily: kMyanmarFont,
                  fontSize: 14,
                  color: kInk,
                ),
              ),
              const Spacer(),
              Text(
                '${controller.speed.toStringAsFixed(2)}×',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: kTeal,
                ),
              ),
            ],
          ),
          Slider(
            value: controller.speed,
            min: 0.6,
            max: 1.6,
            divisions: 20,
            onChanged: busy ? null : controller.setSpeed,
          ),
          const SizedBox(height: 2),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed:
                  busy || controller.planned.isEmpty ? null : controller.exportAudio,
              icon: controller.rendering
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.file_download_outlined, size: 18),
              label: const Text('WAV ဖိုင် သိမ်းမည်'),
              style: OutlinedButton.styleFrom(
                foregroundColor: kTeal,
                side: BorderSide(color: kTeal.withValues(alpha: 0.25)),
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed:
                  busy || controller.planned.isEmpty ? null : controller.exportMp3,
              icon: controller.rendering
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.audiotrack_outlined, size: 18),
              label: const Text('MP3 ဖိုင် သိမ်းမည်'),
              style: OutlinedButton.styleFrom(
                foregroundColor: kGold,
                side: const BorderSide(color: kGoldSoft),
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          if (controller.lastExportPath != null) ...<Widget>[
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PlayerPage(
                      path: controller.lastExportPath!,
                      title: 'အသံ ဖွင့်စက်',
                    ),
                  ),
                ),
                icon: const Icon(Icons.play_circle_outline, size: 18),
                label: const Text('ဖွင့်နားထောင်မည်'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    final int tokens = controller.planned.fold<int>(
      0,
      (int sum, chunk) => sum + chunk.tokenCount,
    );
    return _CardShell(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              _Stat(label: 'အပိုင်း', value: '${controller.planned.length}'),
              const SizedBox(width: 18),
              _Stat(label: 'PHONEME', value: '$tokens'),
              const SizedBox(width: 18),
              _Stat(
                label: 'STYLE',
                value: '${controller.planned.first.styleIndex}',
              ),
            ],
          ),
          if (controller.warnings != null) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              'အသံထွက်မရသော စာလုံး - ${controller.warnings}',
              style: TextStyle(
                fontFamily: kMyanmarFont,
                fontSize: 12,
                height: 1.6,
                color: kGold.withValues(alpha: 0.95),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: kLabelSmall),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: kInk,
          ),
        ),
      ],
    );
  }
}

class _Samples extends StatelessWidget {
  const _Samples({required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const _SectionTitle('နမူနာ စာကြောင်းများ'),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final String sample in samplePassages)
              ActionChip(
                onPressed: () => controller.useSample(sample),
                backgroundColor: kCard,
                side: BorderSide(color: kInk.withValues(alpha: 0.08)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                label: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: Text(
                    sample.length > 34 ? '${sample.substring(0, 34)}…' : sample,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: kMyanmarFont,
                      fontSize: 13.5,
                      color: kInk,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _History extends StatelessWidget {
  const _History({required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const _SectionTitle('မကြာသေးမီ ဖတ်ပြခဲ့သည်'),
        const SizedBox(height: 8),
        for (final String entry in controller.history)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () => controller.useSample(entry),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: kCard,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kInk.withValues(alpha: 0.06)),
                ),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.history_rounded, size: 16, color: kMuted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        entry,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: kMyanmarFont,
                          fontSize: 13.5,
                          height: 1.6,
                          color: kInk,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontFamily: kMyanmarFont,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: kInk,
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: kGold.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontFamily: kMyanmarFont,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFF8A6410),
        ),
      ),
    );
  }
}

class _CardShell extends StatelessWidget {
  const _CardShell({
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kInk.withValues(alpha: 0.06)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: kInk.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}
