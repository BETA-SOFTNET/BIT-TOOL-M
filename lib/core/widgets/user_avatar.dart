import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../models/user_model.dart';

/// Reusable user avatar supporting network images, base64 images, and initials fallback.
class UserAvatar extends StatelessWidget {
  final UserModel? user;
  final double radius;
  final double? fontSize;
  final Color? backgroundColor;

  /// Bounded in-memory cache of decoded base64 avatars to avoid re-decoding on rebuild.
  static final Map<int, Uint8List> _base64Cache = {};
  static const int _maxBase64CacheEntries = 32;

  const UserAvatar({
    super.key,
    required this.user,
    this.radius = 16,
    this.fontSize,
    this.backgroundColor,
  });

  Uint8List? _decodeBase64Cached(String picUrl) {
    final key = picUrl.hashCode;
    final cached = _base64Cache[key];
    if (cached != null) return cached;
    try {
      final base64String =
          picUrl.contains(',') ? picUrl.split(',').last : picUrl;
      final cleanBase64 = base64String.replaceAll(RegExp(r'\s+'), '');
      final bytes = base64Decode(cleanBase64);
      if (_base64Cache.length >= _maxBase64CacheEntries) {
        _base64Cache.remove(_base64Cache.keys.first);
      }
      _base64Cache[key] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor =
        backgroundColor ??
        (isDark ? const Color(0xFF2563EB) : const Color(0xFF0F172A));
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
    final decodeDim = (radius * 2 * dpr).round().clamp(32, 512);

    if (user != null && user!.hasValidProfilePicture) {
      final picUrl = user!.resolvedProfilePictureUrl;
      if (picUrl != null && picUrl.isNotEmpty) {
        if (picUrl.startsWith('assets/')) {
          return ClipOval(
            child: Image.asset(
              picUrl,
              width: radius * 2,
              height: radius * 2,
              cacheWidth: decodeDim,
              cacheHeight: decodeDim,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _buildFallback(bgColor),
            ),
          );
        }

        if (picUrl.startsWith('data:') || picUrl.startsWith('base64,')) {
          final bytes = _decodeBase64Cached(picUrl);
          if (bytes != null) {
            return ClipOval(
              child: Image.memory(
                bytes,
                width: radius * 2,
                height: radius * 2,
                cacheWidth: decodeDim,
                cacheHeight: decodeDim,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _buildFallback(bgColor),
              ),
            );
          }
          return _buildFallback(bgColor);
        }

        return ClipOval(
          child: SizedBox(
            width: radius * 2,
            height: radius * 2,
            child: Image.network(
              picUrl,
              width: radius * 2,
              height: radius * 2,
              cacheWidth: decodeDim,
              cacheHeight: decodeDim,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                return _buildFallback(bgColor);
              },
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return _buildFallback(bgColor);
              },
            ),
          ),
        );
      }
    }

    return _buildFallback(bgColor);
  }

  Widget _buildFallback(Color bgColor) {
    final initials = user?.initials ?? 'U';
    final effectiveFontSize = fontSize ?? (radius * 0.85);

    return CircleAvatar(
      radius: radius,
      backgroundColor: bgColor,
      child: Text(
        initials,
        style: TextStyle(
          color: Colors.white,
          fontSize: effectiveFontSize,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
