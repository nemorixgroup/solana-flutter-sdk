import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:solana_flutter_sdk/src/crypto/bip39/bip39_mnemonic.dart';
import 'package:solana_flutter_sdk/src/crypto/slip10/slip10_ed25519.dart';
import 'package:solana_flutter_sdk/src/crypto/solana_keypair.dart';

void main() {
  // Official SLIP-0010 test vectors for ed25519, independently
  // reproduced in Python (hmac/hashlib + pynacl) before writing these
  // tests, matching https://github.com/satoshilabs/slips/blob/master/slip-0010.md
  final seed1 = _fromHex('000102030405060708090a0b0c0d0e0f');
  final seed2 = _fromHex(
    'fffcf9f6f3f0edeae7e4e1dedbd8d5d2cfccc9c6c3c0bdbab7b4b1aeaba8a5a2'
    '9f9c999693908d8a8784817e7b7875726f6c696663605d5a5754514e4b484542',
  );

  group('Slip10Ed25519.derivePath (official test vectors)', () {
    test('seed 1, m/0H', () async {
      final key = await Slip10Ed25519.derivePath(seed1, "m/0'");
      expect(
        _toHex(key),
        '68e0fe46dfb67e368c75379acec591dad19df3cde26e63b93a8e704f1dade7a3',
      );
    });

    test('seed 1, m/0H/1H/2H/2H/1000000000H (5 levels deep)', () async {
      final key = await Slip10Ed25519.derivePath(
        seed1,
        "m/0'/1'/2'/2'/1000000000'",
      );
      expect(
        _toHex(key),
        '8f94d394a8e8fd6b1bc2f3f49f5c47e385281d5c17e65324b0f62483e37e8793',
      );
    });

    test('seed 2, m/0H/2147483647H/1H/2147483646H/2H (max index)', () async {
      final key = await Slip10Ed25519.derivePath(
        seed2,
        "m/0'/2147483647'/1'/2147483646'/2'",
      );
      expect(
        _toHex(key),
        '551d333177df541ad876a60ea71f00447931c0a9da16f227c11ea080d7391b8d',
      );
    });

    test('"H" and "\'" hardened markers derive the same key', () async {
      final withApostrophe = await Slip10Ed25519.derivePath(seed1, "m/0'/1'");
      final withH = await Slip10Ed25519.derivePath(seed1, 'm/0H/1H');
      expect(_toHex(withApostrophe), _toHex(withH));
    });
  });

  group('Slip10Ed25519.derivePath validation', () {
    test('rejects a path not starting with "m"', () {
      expect(
        () => Slip10Ed25519.derivePath(seed1, "44'/501'"),
        throwsArgumentError,
      );
    });

    test('rejects a non-hardened segment', () {
      expect(
        () => Slip10Ed25519.derivePath(seed1, "m/44'/501'/0'/0"),
        throwsArgumentError,
      );
    });

    test('rejects an empty path segment', () {
      expect(
        () => Slip10Ed25519.derivePath(seed1, "m//0'"),
        throwsArgumentError,
      );
    });

    test('rejects an index at or above 2^31 before the hardened offset', () {
      expect(
        () => Slip10Ed25519.derivePath(seed1, "m/2147483648'"),
        throwsArgumentError,
      );
    });

    test('rejects a path with no derivation levels', () {
      expect(() => Slip10Ed25519.derivePath(seed1, 'm'), throwsArgumentError);
    });

    test('rejects a seed shorter than 16 bytes', () {
      expect(
        () => Slip10Ed25519.derivePath(Uint8List(8), "m/0'"),
        throwsArgumentError,
      );
    });

    test('rejects a seed longer than 64 bytes', () {
      expect(
        () => Slip10Ed25519.derivePath(Uint8List(65), "m/0'"),
        throwsArgumentError,
      );
    });
  });

  group('SolanaKeypair.fromMnemonic', () {
    test('default derivation path is "m/44\'/501\'/0\'/0\'"', () {
      expect(SolanaKeypair.defaultDerivationPath, "m/44'/501'/0'/0'");
    });

    test('derives a keypair matching the manual seed/derive/fromSeed chain',
        () async {
      final mnemonic = await Bip39Mnemonic.generate();

      final viaFactory = await SolanaKeypair.fromMnemonic(mnemonic);

      final seed = await mnemonic.toSeed();
      final derivedSeed = await Slip10Ed25519.derivePath(
        seed,
        SolanaKeypair.defaultDerivationPath,
      );
      final viaManualChain = await SolanaKeypair.fromSeed(derivedSeed);

      expect(_toHex(viaFactory.publicKey), _toHex(viaManualChain.publicKey));
      expect(
        _toHex(viaFactory.privateKey),
        _toHex(viaManualChain.privateKey),
      );
    });

    test('is deterministic for the same mnemonic, path, and passphrase',
        () async {
      final mnemonic = await Bip39Mnemonic.generate();
      final first = await SolanaKeypair.fromMnemonic(mnemonic);
      final second = await SolanaKeypair.fromMnemonic(mnemonic);
      expect(_toHex(first.publicKey), _toHex(second.publicKey));
    });

    test('a different account index derives a different keypair', () async {
      final mnemonic = await Bip39Mnemonic.generate();
      // Uses the default path (account 0); only the second call
      // overrides it, so there is nothing redundant to pass here.
      final account0 = await SolanaKeypair.fromMnemonic(mnemonic);
      final account1 = await SolanaKeypair.fromMnemonic(
        mnemonic,
        derivationPath: "m/44'/501'/1'/0'",
      );
      expect(
        _toHex(account0.publicKey) == _toHex(account1.publicKey),
        isFalse,
      );
    });

    test('forwards passphrase to the mnemonic seed derivation', () async {
      final mnemonic = await Bip39Mnemonic.generate();
      final withoutPassphrase = await SolanaKeypair.fromMnemonic(mnemonic);
      final withPassphrase = await SolanaKeypair.fromMnemonic(
        mnemonic,
        passphrase: 'test',
      );
      expect(
        _toHex(withoutPassphrase.publicKey) == _toHex(withPassphrase.publicKey),
        isFalse,
      );
    });
  });
}

Uint8List _fromHex(String hex) {
  final bytes = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return bytes;
}

String _toHex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
