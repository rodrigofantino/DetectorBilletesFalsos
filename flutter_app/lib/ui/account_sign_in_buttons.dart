import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';

class AccountSignInButtons extends StatelessWidget {
  const AccountSignInButtons({
    super.key,
    required this.spanish,
    this.appleLabel,
    this.googleLabel,
    required this.showApple,
    required this.onApple,
    required this.onGoogle,
  });

  final bool spanish;
  final String? appleLabel;
  final String? googleLabel;
  final bool showApple;
  final VoidCallback? onApple;
  final VoidCallback? onGoogle;

  static const _width = 280.0;
  static const _height = 48.0;
  static const _radius = BorderRadius.all(Radius.circular(22));

  @override
  Widget build(BuildContext context) {
    final ios = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    final spanish = AppScope.of(context).model.locale.startsWith('es');
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _width),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showApple) ...[
              TextButton(
                onPressed: onApple,
                clipBehavior: Clip.antiAlias,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, _height),
                  shape: const RoundedRectangleBorder(borderRadius: _radius),
                  foregroundColor: Colors.black,
                ),
                child: Semantics(
                  label:
                      appleLabel ??
                      (spanish ? 'Continuar con Apple' : 'Continue with Apple'),
                  // Artwork rendered by Apple's Sign in with Apple endpoint.
                  child: Ink.image(
                    image: AssetImage(
                      spanish
                          ? 'assets/ui/apple-sign-in-es.png'
                          : 'assets/ui/apple-sign-in-en.png',
                    ),
                    width: _width,
                    height: _height,
                    fit: BoxFit.contain,
                    colorFilter: onApple == null
                        ? const ColorFilter.mode(
                            Color(0x80FFFFFF),
                            BlendMode.dstIn,
                          )
                        : null,
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            FilledButton(
              onPressed: onGoogle,
              clipBehavior: Clip.antiAlias,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF1F1F1F),
                disabledBackgroundColor: const Color(0x80FFFFFF),
                disabledForegroundColor: const Color(0x991F1F1F),
                side: const BorderSide(color: Color(0xFF747775)),
                padding: EdgeInsets.symmetric(
                  horizontal: ios ? 16 : 12,
                  vertical: 10,
                ),
                minimumSize: const Size(0, _height),
                shape: const RoundedRectangleBorder(borderRadius: _radius),
                textStyle: const TextStyle(
                  fontFamily: 'Google Sans',
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                  height: 20 / 14,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // The multicolor mark from Google's sign-in branding guide.
                  Image.asset(
                    'assets/ui/google-sign-in-mark.png',
                    width: 18,
                    height: 18,
                    excludeFromSemantics: true,
                  ),
                  SizedBox(width: ios ? 12 : 10),
                  Flexible(
                    child: Text(
                      googleLabel ??
                          (spanish
                              ? 'Continuar con Google'
                              : 'Continue with Google'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
