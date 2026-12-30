import "package:flutter/material.dart";
import "package:kelowna_islamic_center/l10n/app_localizations.dart";

/// Shared layout of the setup pages: image, page content and a button.
///
/// The image only gets the height that the content leaves free. When the
/// content does not fit it scrolls, and the button always stays visible.
class IntroPageLayout extends StatelessWidget {
  final List<Widget> children;
  final Widget button;
  final double bottomPadding;
  final bool showAppName;
  final bool isCentered;

  const IntroPageLayout({
    super.key,
    required this.children,
    required this.button,
    this.bottomPadding = 90,
    this.showAppName = true,
    this.isCentered = false,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, constraints) => Column(children: [
            Expanded(
                child: LayoutBuilder(
                    builder: (context, area) => Column(children: [
                          const Expanded(child: _IntroImage()),
                          ConstrainedBox(
                              constraints:
                                  BoxConstraints(maxHeight: area.maxHeight),
                              child: SingleChildScrollView(
                                  padding:
                                      const EdgeInsets.fromLTRB(20, 20, 20, 0),
                                  child: SizedBox(
                                      width: double.infinity,
                                      child: Column(
                                          crossAxisAlignment: isCentered
                                              ? CrossAxisAlignment.center
                                              : CrossAxisAlignment.start,
                                          children: [
                                            if (showAppName) const _AppName(),
                                            ...children,
                                          ])))),
                        ]))),
            Padding(
                // The empty space under the button is only kept on tall screens
                padding: EdgeInsets.fromLTRB(
                    20, 0, 20, constraints.maxHeight < 500 ? 12 : bottomPadding),
                child: Align(
                    alignment: isCentered
                        ? Alignment.center
                        : AlignmentDirectional.centerEnd,
                    heightFactor: 1,
                    child: button)),
          ]));
}

class _IntroImage extends StatelessWidget {
  const _IntroImage();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
      // A strip this thin looks like a glitch, so leave the image out
      builder: (context, constraints) => constraints.maxHeight < 40
          ? const SizedBox.shrink()
          : ShaderMask(
              shaderCallback: (rect) {
                return const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black, Colors.transparent],
                ).createShader(Rect.fromLTRB(0, 0, rect.width, rect.height));
              },
              blendMode: BlendMode.dstIn,
              child: Container(
                decoration: const BoxDecoration(
                    image: DecorationImage(
                  image: AssetImage("assets/images/welcome_back.jpg"),
                  fit: BoxFit.cover,
                )),
              ),
            ));
}

class _AppName extends StatelessWidget {
  const _AppName();

  @override
  Widget build(BuildContext context) => Row(children: [
        const Image(
          image: AssetImage("assets/images/ic_launcher.png"),
          width: 45,
        ),
        const SizedBox(width: 15),
        Flexible(
            child: Text(
          AppLocalizations.of(context)!.kelownaIslamicCenter,
          style: const TextStyle(fontSize: 18),
        )),
      ]);
}
