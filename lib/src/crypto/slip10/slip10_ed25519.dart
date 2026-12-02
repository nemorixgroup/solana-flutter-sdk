import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// SLIP-0010 hierarchical deterministic key derivation, restricted to
/// the Ed25519 curve, as specified at
/// https://github.com/satoshilabs/slips/blob/master/slip-0010.md
///
/// SLIP-0010 extends BIP-32-style derivation to curves other than
/// secp256k1. For Ed25519 specifically, the spec supports only
/// **hardened** derivation (both private-to-private and
/// public-to-public derivation are undefined/unsupported for this
/// curve), so every path component here must be hardened.
///
/// This is the layer between a BIP-39 seed and a Solana keypair:
/// Solana's standard convention derives a keypair by walking the path
/// `m/44'/501'/0'/0'` (BIP-44 coin type 501) over the 64-byte BIP-39
/// seed, then treating the resulting 32 bytes as an Ed25519 seed.
///
/// Usage:
/// ```dart
/// final mnemonicSeed = await mnemonic.toSeed();
/// final derivedSeed = await Slip10Ed25519.derivePath(
///   mnemonicSeed,
///   "m/44'/501'/0'/0'",
/// );
/// final keypair = await SolanaKeypair.fromSeed(derivedSeed);
/// ```
class Slip10Ed25519 {
  Slip10Ed25519._();

  /// The fixed HMAC key the spec defines for Ed25519 master key
  /// generation, as its exact ASCII bytes.
  static final List<int> _curveKey = utf8.encode('ed25519 seed');

  /// Smallest seed length SLIP-0010 allows (128 bits).
  static const int _minSeedBytes = 16;

  /// Largest seed length SLIP-0010 allows (512 bits).
  static const int _maxSeedBytes = 64;

  /// The hardened-index boundary (2^31); every path component in
  /// ed25519 derivation must be at or above this value.
  static const int _hardenedOffset = 0x80000000;

  /// Derives the 32-byte Ed25519 private key at [path], starting from
  /// [seed] (the master seed, e.g. a BIP-39 seed).
  ///
  /// [path] must start with `m` and use only hardened components,
  /// e.g. `"m/44'/501'/0'/0'"`. Both `'` and `H` are accepted as the
  /// hardened marker, matching common BIP-32/SLIP-0010 notation.
  ///
  /// Throws [ArgumentError] if [seed] is outside the 16-64 byte range
  /// SLIP-0010 allows, if [path] does not start with `m`, or if any
  /// component is missing its hardened marker or out of range.
  static Future<Uint8List> derivePath(Uint8List seed, String path) async {
    if (seed.length < _minSeedBytes || seed.length > _maxSeedBytes) {
      throw ArgumentError.value(
        seed.length,
        'seed.length',
        'Must be between $_minSeedBytes and $_maxSeedBytes bytes',
      );
    }

    final indices = _parsePath(path);

    // Walk from the master node, applying one hardened derivation
    // step per path component.
    var node = await _masterNode(seed);
    for (final index in indices) {
      node = await _deriveHardenedChild(node, index);
    }

    return node.key;
  }

  /// Generates the master key and chain code from [seed], per the
  /// spec's `I = HMAC-SHA512(Key = "ed25519 seed", Data = seed)`.
  static Future<_Slip10Node> _masterNode(Uint8List seed) async {
    final mac = await Hmac.sha512().calculateMac(
      seed,
      secretKey: SecretKey(_curveKey),
    );
    return _Slip10Node.fromMacBytes(mac.bytes);
  }

  /// Derives the hardened child at [index] of [parent], per the
  /// spec's `I = HMAC-SHA512(Key = c_par, Data = 0x00 || k_par || i)`.
  ///
  /// [index] must already include the hardened offset (`>= 2^31`).
  static Future<_Slip10Node> _deriveHardenedChild(
    _Slip10Node parent,
    int index,
  ) async {
    // Build the 37-byte input: a 0x00 pad byte, the 32-byte parent
    // private key, then the index as 4 big-endian bytes.
    final data = Uint8List(37);
    data[0] = 0x00;
    data.setRange(1, 33, parent.key);
    final indexBytes = ByteData(4)..setUint32(0, index);
    data.setRange(33, 37, indexBytes.buffer.asUint8List());

    final mac = await Hmac.sha512().calculateMac(
      data,
      secretKey: SecretKey(parent.chainCode),
    );
    return _Slip10Node.fromMacBytes(mac.bytes);
  }

  /// Parses a path string such as `"m/44'/501'/0'/0'"` into the raw
  /// hardened indices to walk, each already offset by 2^31.
  static List<int> _parsePath(String path) {
    final segments = path.trim().split('/');
    if (segments.isEmpty || segments.first != 'm') {
      throw ArgumentError.value(path, 'path', 'Must start with "m"');
    }

    final indices = <int>[];
    for (final segment in segments.skip(1)) {
      if (segment.isEmpty) {
        throw ArgumentError.value(path, 'path', 'Contains an empty segment');
      }

      final marker = segment[segment.length - 1];
      final isHardened = marker == "'" || marker.toLowerCase() == 'h';
      if (!isHardened) {
        throw ArgumentError.value(
          path,
          'path',
          'Segment "$segment" is not hardened; ed25519 (SLIP-0010) only '
              'supports hardened derivation, mark it with "\'" or "H"',
        );
      }

      final number = int.tryParse(segment.substring(0, segment.length - 1));
      if (number == null || number < 0 || number >= _hardenedOffset) {
        throw ArgumentError.value(
          segment,
          'path',
          'Must be a non-negative integer below 2^31, before the '
              'hardened marker',
        );
      }

      indices.add(_hardenedOffset + number);
    }

    if (indices.isEmpty) {
      throw ArgumentError.value(
        path,
        'path',
        'Must contain at least one derivation level',
      );
    }

    return indices;
  }
}

/// A single node (key + chain code) produced during SLIP-0010
/// derivation. Internal only: callers only ever need the final
/// derived key, which [Slip10Ed25519.derivePath] returns directly.
class _Slip10Node {
  _Slip10Node({required this.key, required this.chainCode});

  /// Splits a 64-byte HMAC-SHA512 output into its two defined halves:
  /// `I_L` (bytes 0-31), the key, and `I_R` (bytes 32-63), the chain
  /// code.
  factory _Slip10Node.fromMacBytes(List<int> macBytes) {
    final bytes = Uint8List.fromList(macBytes);
    return _Slip10Node(
      key: Uint8List.sublistView(bytes, 0, 32),
      chainCode: Uint8List.sublistView(bytes, 32, 64),
    );
  }

  /// 32-byte node key (`I_L`): the master/child private key.
  final Uint8List key;

  /// 32-byte node chain code (`I_R`), used to derive the next level.
  final Uint8List chainCode;
}
