import 'package:material_ui/material_ui.dart';

import 'package:nara_tts/app/palette.dart';
import 'package:nara_tts/app/theme.dart';
import 'package:nara_tts/core/settings/app_settings.dart';
import 'package:nara_tts/core/settings/app_strings.dart';

class DocsPage extends StatelessWidget {
  const DocsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 34),
              children: <Widget>[
                _Header(title: l.docsTitle, subtitle: l.docsSubtitle),
                const SizedBox(height: 16),
                _DocsCard(
                  icon: Icons.rocket_launch_outlined,
                  title: l.quickStart,
                  children: <Widget>[
                    _NumberedStep(
                      index: 1,
                      title: l.stepRegister,
                      body: l.t(
                        'Get Started မှ စတင်ပြီး Gmail လိပ်စာ ထည့်ပါ။',
                        'Start from Get Started and enter your Gmail address.',
                      ),
                    ),
                    _NumberedStep(
                      index: 2,
                      title: l.stepCode,
                      body: l.t(
                        'Admin က အတည်ပြုပြီးနောက် Code 6 လုံး ပေးပါမည်။',
                        'The admin approves the request and gives you a 6-digit code.',
                      ),
                    ),
                    _NumberedStep(
                      index: 3,
                      title: l.voicesTitle,
                      body: l.t(
                        'အသံတစ်ခုကို ဒေါင်းလုပ်ပါ။ တစ်ခုလျှင် ၁၈၆ MB ခန့် ရှိသည်။',
                        'Download one voice. Each is about 186 MB.',
                      ),
                    ),
                    _NumberedStep(
                      index: 4,
                      title: l.generatorTitle,
                      body: l.t(
                        'စာသား ရိုက်ထည့်ပြီး ဖတ်ပြမည် ကို နှိပ်ပါ။',
                        'Type your text and tap Speak.',
                      ),
                    ),
                    _NumberedStep(
                      index: 5,
                      title: l.exportTitle,
                      body: l.t(
                        'WAV သို့မဟုတ် MP3 ဖိုင်အဖြစ် သိမ်းပြီး မျှဝေနိုင်သည်။',
                        'Save the result as WAV or MP3 and share it.',
                      ),
                      last: true,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _DocsCard(
                  icon: Icons.account_tree_outlined,
                  title: l.pipeline,
                  children: <Widget>[
                    Text(
                      l.pipelineDesc,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 13,
                        height: 1.75,
                        color: p.muted,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _PipelineStep(
                      icon: Icons.dashboard_customize_outlined,
                      title: 'Flutter TTS Generator',
                      body: l.t(
                        'စာသားနှင့် အသံ ရွေးချယ်မှုကို လက်ခံသည်။',
                        'Collects text and voice settings.',
                      ),
                    ),
                    _PipelineArrow(),
                    _PipelineStep(
                      icon: Icons.tune_rounded,
                      title: 'TTS Provider',
                      body: l.t(
                        'စာသားကို ပုံမှန်ပြုလုပ်ပြီး အပိုင်းများ ခွဲသည်။',
                        'Normalises text and plans chunks.',
                      ),
                    ),
                    _PipelineArrow(),
                    _PipelineStep(
                      icon: Icons.swap_horiz_rounded,
                      title: 'Nara MethodChannel',
                      body: l.t(
                        'Dart မှ Kotlin သို့ ချိတ်ဆက်သည်။',
                        'Bridges Dart to Kotlin.',
                      ),
                    ),
                    _PipelineArrow(),
                    _PipelineStep(
                      icon: Icons.memory_rounded,
                      title: 'Kotlin Nara Engine',
                      body: l.t(
                        'Nara Mini v1 မော်ဒယ်ကို ဖုန်းပေါ်တွင် မောင်းနှင်သည်။',
                        'Runs the Nara Mini v1 model on-device.',
                      ),
                    ),
                    _PipelineArrow(),
                    _PipelineStep(
                      icon: Icons.hub_outlined,
                      title: 'ONNX Runtime',
                      body: l.t(
                        'Encoder/decoder ကို တိုက်ရိုက် တွက်ချက်သည်။',
                        'Runs encoder and decoder inference.',
                      ),
                    ),
                    _PipelineArrow(),
                    _PipelineStep(
                      icon: Icons.graphic_eq_rounded,
                      title: 'FloatArray Audio',
                      body: l.t(
                        'PCM အသံနမူနာများ ထွက်လာသည်။',
                        'Produces PCM audio samples.',
                      ),
                    ),
                    _PipelineArrow(),
                    _PipelineStep(
                      icon: Icons.file_download_outlined,
                      title: 'WAV / MP3 Export',
                      body: l.t(
                        'နမူနာများကို WAV သို့မဟုတ် MP3 ဖိုင်အဖြစ် ရေးသည်။',
                        'Writes the samples as WAV or MP3.',
                      ),
                    ),
                    _PipelineArrow(),
                    _PipelineStep(
                      icon: Icons.play_circle_outline_rounded,
                      title: 'Flutter Audio Player',
                      body: l.t(
                        'ထုတ်ထားသော ဖိုင်ကို ဖွင့်နားထောင်သည်။',
                        'Plays the exported file.',
                      ),
                      last: true,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _DocsCard(
                  icon: Icons.record_voice_over_outlined,
                  title: l.voicesTitle,
                  children: <Widget>[
                    Text(
                      l.voicesBody,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 13,
                        height: 1.75,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _DocsCard(
                  icon: Icons.audiotrack_outlined,
                  title: l.exportTitle,
                  children: <Widget>[
                    Text(
                      l.exportBody,
                      style: TextStyle(
                        fontFamily: l.isMyanmar ? kMyanmarFont : null,
                        fontSize: 13,
                        height: 1.75,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _DocsCard(
                  icon: Icons.help_outline_rounded,
                  title: l.faqTitle,
                  children: <Widget>[
                    _FaqTile(question: l.faqInternetQ, answer: l.faqInternetA),
                    _FaqTile(question: l.faqSizeQ, answer: l.faqSizeA),
                    _FaqTile(question: l.faqCodeQ, answer: l.faqCodeA),
                    _FaqTile(question: l.faqPhoneQ, answer: l.faqPhoneA),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          style: TextStyle(
            fontFamily: l.isMyanmar ? kMyanmarFont : null,
            fontSize: 28,
            fontWeight: FontWeight.w700,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: TextStyle(
            fontFamily: l.isMyanmar ? kMyanmarFont : null,
            fontSize: 13,
            height: 1.7,
            color: p.muted,
          ),
        ),
      ],
    );
  }
}

class _DocsCard extends StatelessWidget {
  const _DocsCard({
    required this.icon,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.ink.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 19, color: p.gold),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontFamily: l.isMyanmar ? kMyanmarFont : null,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

class _NumberedStep extends StatelessWidget {
  const _NumberedStep({
    required this.index,
    required this.title,
    required this.body,
    this.last = false,
  });

  final int index;
  final String title;
  final String body;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Column(
            children: <Widget>[
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.teal,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$index',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: p.onTeal,
                  ),
                ),
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 1.4,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: p.ink.withValues(alpha: 0.10),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    body,
                    style: TextStyle(
                      fontFamily: l.isMyanmar ? kMyanmarFont : null,
                      fontSize: 12.5,
                      height: 1.65,
                      color: p.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PipelineStep extends StatelessWidget {
  const _PipelineStep({
    required this.icon,
    required this.title,
    required this.body,
    this.last = false,
  });

  final IconData icon;
  final String title;
  final String body;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: BoxDecoration(
        color: p.gold.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.gold.withValues(alpha: 0.20)),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: p.teal.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: p.teal),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                Text(
                  body,
                  style: TextStyle(
                    fontFamily: l.isMyanmar ? kMyanmarFont : null,
                    fontSize: 11.5,
                    height: 1.55,
                    color: p.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PipelineArrow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Icon(
        Icons.keyboard_arrow_down_rounded,
        size: 18,
        color: p.gold.withValues(alpha: 0.75),
      ),
    );
  }
}

class _FaqTile extends StatelessWidget {
  const _FaqTile({required this.question, required this.answer});

  final String question;
  final String answer;

  @override
  Widget build(BuildContext context) {
    final NaraPalette p = context.palette;
    final L10n l = context.l10n;
    return Theme(
      data: Theme.of(context).copyWith(
        dividerColor: Colors.transparent,
        splashColor: Colors.transparent,
      ),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 10),
        iconColor: p.gold,
        collapsedIconColor: p.muted,
        title: Text(
          question,
          style: TextStyle(
            fontFamily: l.isMyanmar ? kMyanmarFont : null,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: p.ink,
          ),
        ),
        children: <Widget>[
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              answer,
              style: TextStyle(
                fontFamily: l.isMyanmar ? kMyanmarFont : null,
                fontSize: 12.5,
                height: 1.7,
                color: p.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
