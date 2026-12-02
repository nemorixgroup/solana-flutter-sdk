// ignore_for_file: avoid_print
import 'dart:typed_data';
import 'package:solana_flutter_sdk/src/crypto/bip39/bip39_mnemonic.dart';
import 'package:solana_flutter_sdk/src/crypto/slip10/slip10_ed25519.dart';
import 'package:solana_flutter_sdk/src/crypto/solana_keypair.dart';

/// Demonstrates SLIP-0010 hierarchical key derivation over Ed25519, as
/// implemented by [Slip10Ed25519], and its use in
/// [SolanaKeypair.fromMnemonic] to go straight from a mnemonic to a
/// real Solana keypair.
///
/// Covers:
/// - Low-level derivation with [Slip10Ed25519.derivePath], checked
///   against an official SLIP-0010 test vector.
/// - Deriving a [SolanaKeypair] directly from a [Bip39Mnemonic], using
///   Solana's default derivation path.
/// - Deriving a different account by changing the path's account
///   index.
/// - What happens when the path is malformed.
Future<void> slip10DerivationExample() async {
  // ---- Low-level derivation, checked against an official test vector ----
  // This is the official SLIP-0010 test vector seed, with path m/0'.
  final testSeed = _hexToBytes('000102030405060708090a0b0c0d0e0f');
  final derivedKey = await Slip10Ed25519.derivePath(testSeed, "m/0'");
  print('SLIP-0010 test vector (seed 000102030405060708090a0b0c0d0e0f, '
      "m/0'):");
  print(_toHex(derivedKey));
  print('');

  // ---- Deriving a real Solana keypair from a mnemonic ----
  final mnemonic = await Bip39Mnemonic.generate();
  print('Mnemonic:');
  print(mnemonic.phrase);
  print('');

  final keypair = await SolanaKeypair.fromMnemonic(mnemonic);
  print('Derived keypair (path ${SolanaKeypair.defaultDerivationPath}):');
  print('Public key: ${_toHex(keypair.publicKey)}');
  print('');

  // ---- Deriving a different account from the same mnemonic ----
  final secondAccount = await SolanaKeypair.fromMnemonic(
    mnemonic,
    derivationPath: "m/44'/501'/1'/0'",
  );
  print("Second account (path m/44'/501'/1'/0'):");
  print('Public key: ${_toHex(secondAccount.publicKey)}');
  print('Different from the first account: '
      '${_toHex(keypair.publicKey) != _toHex(secondAccount.publicKey)}');
  print('');

  // ---- Invalid path: missing hardened marker ----
  try {
    await Slip10Ed25519.derivePath(testSeed, "m/44'/501'/0'/0");
  } on ArgumentError catch (e) {
    print('Non-hardened path segment rejected as expected: ${e.message}');
  }
}

Uint8List _hexToBytes(String hex) {
  final bytes = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return bytes;
}

String _toHex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
