import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api.dart';
import '../core/theme.dart';

/// Hasil pilihan di lembar foto: file baru, atau permintaan hapus.
class PhotoChoice {
  final XFile? file;
  final bool delete;
  const PhotoChoice.file(this.file) : delete = false;
  const PhotoChoice.delete()
      : file = null,
        delete = true;
}

/// Lembar pilihan: Ambil foto · Pilih dari galeri · Hapus foto (bila sudah ada).
Future<PhotoChoice?> pickPhoto(BuildContext context, {required String title, required bool hasPhoto}) async {
  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 8), child: Text(title, style: AppText.sheetTitle)),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined, color: AppColors.brand),
            title: const Text('Ambil foto', style: TextStyle(fontWeight: FontWeight.w700)),
            onTap: () => Navigator.pop(c, 'camera'),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined, color: AppColors.brand),
            title: const Text('Pilih dari galeri', style: TextStyle(fontWeight: FontWeight.w700)),
            onTap: () => Navigator.pop(c, 'gallery'),
          ),
          if (hasPhoto)
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
              title: const Text('Hapus foto', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.danger)),
              onTap: () => Navigator.pop(c, 'delete'),
            ),
        ]),
      ),
    ),
  );
  if (action == null) return null;
  if (action == 'delete') return const PhotoChoice.delete();
  final x = await ImagePicker().pickImage(
    source: action == 'camera' ? ImageSource.camera : ImageSource.gallery,
    maxWidth: 1200,
    maxHeight: 1200,
    imageQuality: 85,
  );
  return x == null ? null : PhotoChoice.file(x);
}

/// Unggah foto ke endpoint PUT (field "photo"). Mengembalikan JSON respons API.
Future<dynamic> uploadPhoto(String path, XFile file) async {
  final form = FormData.fromMap({
    'photo': await MultipartFile.fromFile(file.path, filename: 'foto.jpg', contentType: DioMediaType('image', 'jpeg')),
  });
  return Api.I.uploadPut(path, form);
}

/// Kotak foto bulat-sudut dengan cadangan (ikon/inisial) bila belum ada foto atau gagal dimuat.
/// Bila [onTap] diisi, tampil lencana kamera kecil di pojok sebagai tanda bisa diubah.
class PhotoBox extends StatelessWidget {
  final String? url;
  final double size;
  final double radius;
  final Widget fallback;
  final VoidCallback? onTap;
  final bool busy;
  final String semanticLabel;
  const PhotoBox({
    super.key,
    required this.url,
    required this.fallback,
    this.size = 52,
    this.radius = 16,
    this.onTap,
    this.busy = false,
    this.semanticLabel = 'Foto',
  });

  @override
  Widget build(BuildContext context) {
    final img = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: url == null
            ? fallback
            : Image.network(
                Api.I.media(url!),
                fit: BoxFit.cover,
                cacheWidth: (size * 3).round(),
                errorBuilder: (_, _, _) => fallback,
                loadingBuilder: (_, child, p) => p == null ? child : Container(color: AppColors.surface2),
              ),
      ),
    );
    final box = Stack(clipBehavior: Clip.none, children: [
      img,
      if (busy)
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: const ColoredBox(
              color: Colors.black38,
              child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))),
            ),
          ),
        ),
      if (onTap != null && !busy)
        Positioned(
          right: -4,
          bottom: -4,
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(color: AppColors.brand, shape: BoxShape.circle, border: Border.all(color: AppColors.surface, width: 2)),
            child: const Icon(Icons.photo_camera_rounded, size: 12, color: Colors.white),
          ),
        ),
    ]);
    if (onTap == null) return Semantics(image: true, label: semanticLabel, child: box);
    return Semantics(button: true, label: '$semanticLabel, ketuk untuk mengubah', child: GestureDetector(onTap: busy ? null : onTap, child: box));
  }
}
