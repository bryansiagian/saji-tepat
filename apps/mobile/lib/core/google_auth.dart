import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'theme.dart';

/// Web Client ID dari Google Cloud Console (juga dipakai backend untuk verifikasi ID Token).
const String kGoogleClientId = String.fromEnvironment(
  'GOOGLE_CLIENT_ID',
  defaultValue: '342456706355-c5g9f50m4tl7mqune4mk8etpnsskf47l.apps.googleusercontent.com',
);

/// Memunculkan pemilih akun Google dan mengembalikan ID Token (null bila dibatalkan pengguna).
Future<String?> pickGoogleIdToken() async {
  final g = GoogleSignIn(serverClientId: kGoogleClientId, scopes: const ['email', 'profile']);
  try {
    // Selalu reset pilihan sebelumnya agar pengguna bebas memilih akun (penting saat menautkan akun berbeda).
    try {
      await g.signOut();
    } catch (_) {}
    final acc = await g.signIn();
    if (acc == null) return null;
    final auth = await acc.authentication;
    final token = auth.idToken;
    if (token == null || token.isEmpty) {
      throw Exception('Token Google tidak tersedia. Pastikan Google Play Services aktif dan SHA-1 terdaftar.');
    }
    return token;
  } on PlatformException catch (e) {
    if (e.code == 'sign_in_canceled' || e.code == 'canceled') return null;
    throw Exception('Gagal masuk Google (${e.code}). Pastikan Google Play Services aktif & konfigurasi SHA-1 sesuai.');
  }
}

/// Tombol seragam untuk Masuk / Daftar / Tautkan dengan Google.
class GoogleButton extends StatelessWidget {
  final String label;
  final bool busy;
  final VoidCallback? onPressed;

  const GoogleButton({super.key, required this.label, this.busy = false, this.onPressed});

  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: busy ? null : onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 50),
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.ink,
          side: const BorderSide(color: AppColors.lineStrong),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (busy)
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
          else
            const _GoogleGIcon(size: 18),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
            ),
          ),
        ]),
      );
}

class _GoogleGIcon extends StatelessWidget {
  final double size;
  const _GoogleGIcon({this.size = 18});

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _GoogleGPainter());
}

class _GoogleGPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);

    Paint fill(Color col) => Paint()
      ..color = col
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final blue = Path()
      ..moveTo(22.56, 12.25)
      ..relativeCubicTo(0, -0.78, -0.07, -1.53, -0.2, -2.25)
      ..lineTo(12, 10.0)
      ..relativeLineTo(0, 4.26)
      ..relativeLineTo(5.92, 0)
      ..relativeCubicTo(-0.26, 1.37, -1.04, 2.53, -2.21, 3.31)
      ..relativeLineTo(0, 2.77)
      ..relativeLineTo(3.57, 0)
      ..relativeCubicTo(2.08, -1.92, 3.28, -4.74, 3.28, -8.09)
      ..close();

    final green = Path()
      ..moveTo(12, 23)
      ..relativeCubicTo(2.97, 0, 5.46, -0.98, 7.28, -2.66)
      ..relativeLineTo(-3.57, -2.77)
      ..relativeCubicTo(-0.98, 0.66, -2.23, 1.06, -3.71, 1.06)
      ..relativeCubicTo(-2.86, 0, -5.29, -1.93, -6.16, -4.53)
      ..lineTo(2.18, 14.10)
      ..relativeLineTo(0, 2.84)
      ..cubicTo(3.99, 20.53, 7.7, 23, 12, 23)
      ..close();

    final yellow = Path()
      ..moveTo(5.84, 14.09)
      ..relativeCubicTo(-0.22, -0.66, -0.35, -1.36, -0.35, -2.09)
      ..relativeCubicTo(0.0, -0.73, 0.13, -1.43, 0.35, -2.09)
      ..lineTo(5.84, 7.07)
      ..lineTo(2.18, 7.07)
      ..cubicTo(1.43, 8.55, 1, 10.22, 1, 12)
      ..relativeCubicTo(0, 1.78, 0.43, 3.45, 1.18, 4.93)
      ..relativeLineTo(2.85, -2.22)
      ..relativeLineTo(0.81, -0.62)
      ..close();

    final red = Path()
      ..moveTo(12, 5.38)
      ..relativeCubicTo(1.62, 0, 3.06, 0.56, 4.21, 1.64)
      ..relativeLineTo(3.15, -3.15)
      ..cubicTo(17.45, 2.09, 14.97, 1, 12, 1)
      ..cubicTo(7.7, 1, 3.99, 3.47, 2.18, 7.07)
      ..relativeLineTo(3.66, 2.84)
      ..relativeCubicTo(0.87, -2.6, 3.3, -4.53, 6.16, -4.53)
      ..close();

    canvas.drawPath(blue, fill(const Color(0xFF4285F4)));
    canvas.drawPath(green, fill(const Color(0xFF34A853)));
    canvas.drawPath(yellow, fill(const Color(0xFFFBBC05)));
    canvas.drawPath(red, fill(const Color(0xFFEA4335)));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
