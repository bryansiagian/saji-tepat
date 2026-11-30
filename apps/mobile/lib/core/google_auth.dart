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
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.42;
    final sw = size.width * 0.18;
    final rect = Rect.fromCircle(center: c, radius: r);
    Paint stroke(Color col) => Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeCap = StrokeCap.butt;

    canvas.drawArc(rect, -0.55, 1.5, false, stroke(const Color(0xFF4285F4)));
    canvas.drawArc(rect, 0.95, 1.35, false, stroke(const Color(0xFF34A853)));
    canvas.drawArc(rect, 2.30, 1.25, false, stroke(const Color(0xFFFBBC05)));
    canvas.drawArc(rect, 3.55, 1.85, false, stroke(const Color(0xFFEA4335)));
    canvas.drawLine(
      Offset(c.dx, c.dy),
      Offset(c.dx + r + sw * 0.35, c.dy),
      stroke(const Color(0xFF4285F4)),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
