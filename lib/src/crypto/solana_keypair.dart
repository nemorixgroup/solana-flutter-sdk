import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'package:solana_flutter_sdk/src/crypto/bip39/bip39_mnemonic.dart';
import 'package:solana_flutter_sdk/src/crypto/slip10/slip10_ed25519.dart';

/// A Solana Ed25519 keypair: a public key and its matching private key.
///
/// Solana identifies every account by a 32-byte Ed25519 public key
/// (see https://solana.com/docs/core/accounts). This class covers
/// keypair generation, import, message signing/verification, and
/// mnemonic-based derivation, using
/// [package:cryptography](https://pub.dev/packages/cryptography)'s
/// [Ed25519] implementation for every operation.
///
/// The private key exposed here ([privateKey]) is always the raw 32-byte
/// Ed25519 seed, not the 64-byte `secretKey` format used by some
/// Solana tooling (e.g. the Solana CLI's `id.json`, or
/// `@solana/web3.js`'s `Keypair.secretKey`, which concatenates the
/// seed with the public key). [fromSecretKey] accepts that 64-byte
/// format on import but still stores/exposes only the 32-byte seed.
///
/// Usage:
/// ```dart
/// // Generate a brand-new random keypair.
/// final keypair = await SolanaKeypair.generate();
///
/// // Recreate a keypair from a known 32-byte seed.
/// final restored = await SolanaKeypair.fromSeed(seed);
///
/// // Import a keypair from a Solana CLI id.json (64-byte secretKey).
/// final imported = await SolanaKeypair.fromSecretKey(secretKeyBytes);
///
/// // Derive a keypair from a BIP-39 mnemonic, Solana's standard way.
/// final mnemonic = await Bip39Mnemonic.generate();
/// final derived = await SolanaKeypair.fromMnemonic(mnemonic);
///
/// // Sign a message, then verify it against the public key alone.
/// final signature = await keypair.sign(messageBytes);
/// final isValid = await SolanaKeypair.verifySignature(
///   keypair.publicKey,
///   messageBytes,
///   signature,
/// );
/// ```
class SolanaKeypair {
  SolanaKeypair._({
    required this.publicKey,
    required this.privateKey,
  });

  /// The 32-byte Ed25519 public key.
  ///
  /// This is the raw form of what becomes the Solana account address
  /// once Base58-encoded (added in Phase 2, Addresses & Encoding).
  final Uint8List publicKey;

  /// The 32-byte Ed25519 private key seed.
  ///
  /// Treat as sensitive: never log, print, or transmit this value.
  /// [toString] deliberately omits it.
  final Uint8List privateKey;

  /// The Ed25519 algorithm instance used for all keypair operations.
  static final Ed25519 _algorithm = Ed25519();

  /// The exact byte length of a raw Ed25519 seed/private/public key.
  static const int _seedLength = 32;

  /// The exact byte length of Solana's concatenated `secretKey` format
  /// (32-byte seed + 32-byte public key).
  static const int _secretKeyLength = 64;

  /// The exact byte length of an Ed25519 signature.
  static const int _signatureLength = 64;

  /// Solana's standard derivation path: BIP-44 coin type 501, account
  /// 0, change 0. The same default `solana-keygen --derivation-path`
  /// falls back to when no explicit path is given.
  static const String defaultDerivationPath = "m/44'/501'/0'/0'";

  /// Generates a new, random Ed25519 keypair.
  ///
  /// Each call produces a different keypair, drawn from a
  /// cryptographically secure random source supplied by
  /// `package:cryptography`.
  static Future<SolanaKeypair> generate() async {
    // Ask package:cryptography for a fresh random Ed25519 keypair.
    final keyPair = await _algorithm.newKeyPair();

    // Extract the public key half (32 bytes).
    final publicKey = await keyPair.extractPublicKey();

    // Extract the private key half: the 32-byte seed.
    final privateKeyBytes = await keyPair.extractPrivateKeyBytes();

    return SolanaKeypair._(
      publicKey: Uint8List.fromList(publicKey.bytes),
      privateKey: Uint8List.fromList(privateKeyBytes),
    );
  }

  /// Deterministically recreates a keypair from a 32-byte Ed25519 seed.
  ///
  /// The same [seed] always produces the same keypair, so this is how
  /// a previously generated keypair is restored (e.g. from secure
  /// storage) without keeping the public key around separately.
  ///
  /// Throws [ArgumentError] if [seed] is not exactly 32 bytes.
  static Future<SolanaKeypair> fromSeed(Uint8List seed) async {
    // Validate length upfront so the error clearly names the problem,
    // instead of surfacing as an opaque failure from the algorithm.
    if (seed.length != _seedLength) {
      throw ArgumentError.value(
        seed.length,
        'seed.length',
        'Ed25519 seed must be exactly $_seedLength bytes',
      );
    }

    // Derive the key pair deterministically from the seed.
    final keyPair = await _algorithm.newKeyPairFromSeed(seed);
    final publicKey = await keyPair.extractPublicKey();

    return SolanaKeypair._(
      publicKey: Uint8List.fromList(publicKey.bytes),
      privateKey: Uint8List.fromList(seed),
    );
  }

  /// Imports a keypair from Solana's 64-byte `secretKey` format:
  /// a 32-byte seed followed by its 32-byte public key, concatenated.
  ///
  /// This is the format used by the Solana CLI's `id.json` keypair
  /// files (`solana-keygen`) and by `@solana/web3.js`'s
  /// `Keypair.secretKey`, so it is the natural entry point for
  /// importing keys generated outside this SDK.
  ///
  /// The embedded public key (bytes 32-63) is cross-checked against
  /// the public key derived from the embedded seed (bytes 0-31), to
  /// catch a corrupted or hand-edited `secretKey` early rather than
  /// silently producing a keypair with a mismatched address.
  ///
  /// Throws [ArgumentError] if [secretKey] is not exactly 64 bytes,
  /// or if the embedded public key does not match the one derived
  /// from the embedded seed.
  static Future<SolanaKeypair> fromSecretKey(Uint8List secretKey) async {
    if (secretKey.length != _secretKeyLength) {
      throw ArgumentError.value(
        secretKey.length,
        'secretKey.length',
        'Solana secretKey must be exactly $_secretKeyLength bytes '
            '($_seedLength-byte seed + $_seedLength-byte public key)',
      );
    }

    // Split the 64 bytes into its two halves.
    final seed = Uint8List.sublistView(secretKey, 0, _seedLength);
    final embeddedPublicKey =
        Uint8List.sublistView(secretKey, _seedLength, _secretKeyLength);

    // Re-derive the keypair from the seed half alone.
    final keypair = await fromSeed(Uint8List.fromList(seed));

    // Confirm the embedded public key matches what the seed derives,
    // so a mismatched/corrupted secretKey fails loudly on import.
    if (!_bytesEqual(keypair.publicKey, embeddedPublicKey)) {
      throw ArgumentError(
        'secretKey is invalid: the embedded public key does not match '
        'the public key derived from the embedded seed',
      );
    }

    return keypair;
  }

  /// Derives a keypair from a [mnemonic], following Solana's standard
  /// hierarchical derivation convention: SLIP-0010 over Ed25519,
  /// walking [derivationPath] from the mnemonic's BIP-39 seed.
  ///
  /// [derivationPath] defaults to [defaultDerivationPath]
  /// (`m/44'/501'/0'/0'`), the same default `solana-keygen` falls
  /// back to when `--derivation-path` is given with no value. Every
  /// component of the path must be hardened; see
  /// [Slip10Ed25519.derivePath] for the full rule and accepted
  /// notation.
  ///
  /// [passphrase] is the mnemonic's own optional BIP-39 passphrase
  /// (the "25th word"), forwarded to [Bip39Mnemonic.toSeed]; it is
  /// unrelated to the derivation path itself.
  ///
  /// Throws [ArgumentError] if [derivationPath] is malformed, or if
  /// [passphrase] is non-ASCII (see [Bip39Mnemonic.toSeed]).
  static Future<SolanaKeypair> fromMnemonic(
    Bip39Mnemonic mnemonic, {
    String derivationPath = defaultDerivationPath,
    String passphrase = '',
  }) async {
    final seed = await mnemonic.toSeed(passphrase: passphrase);
    final derivedSeed = await Slip10Ed25519.derivePath(seed, derivationPath);
    return fromSeed(derivedSeed);
  }

  /// Signs [message] with this keypair's private key, producing a
  /// 64-byte Ed25519 signature.
  ///
  /// Every required signer on a Solana transaction provides a
  /// signature of this form over the serialized message
  /// (see https://solana.com/docs/core/transactions). Building and
  /// signing an actual Solana transaction message comes in a later
  /// phase; this method covers the underlying Ed25519 primitive only.
  ///
  /// Ed25519 signing is deterministic: signing the same [message]
  /// with the same keypair always produces the same signature, unlike
  /// some other signature schemes.
  Future<Uint8List> sign(Uint8List message) async {
    // Rebuild the algorithm's key pair representation from the raw
    // seed, since package:cryptography signs using its own KeyPair
    // type rather than raw bytes directly.
    final keyPair = await _algorithm.newKeyPairFromSeed(privateKey);

    final signature = await _algorithm.sign(message, keyPair: keyPair);

    return Uint8List.fromList(signature.bytes);
  }

  /// Verifies that [signature] is a valid Ed25519 signature of
  /// [message], produced by the private key matching [publicKey].
  ///
  /// This is a static method, not an instance method, because
  /// verifying a signature only ever needs the signer's public key,
  /// never a private key: the common case is verifying a signature
  /// produced by someone else's keypair, which this SDK has no
  /// [SolanaKeypair] instance for in the first place.
  ///
  /// Throws [ArgumentError] if [publicKey] is not exactly 32 bytes,
  /// or [signature] is not exactly 64 bytes.
  static Future<bool> verifySignature(
    Uint8List publicKey,
    Uint8List message,
    Uint8List signature,
  ) async {
    if (publicKey.length != _seedLength) {
      throw ArgumentError.value(
        publicKey.length,
        'publicKey.length',
        'Ed25519 public key must be exactly $_seedLength bytes',
      );
    }
    if (signature.length != _signatureLength) {
      throw ArgumentError.value(
        signature.length,
        'signature.length',
        'Ed25519 signature must be exactly $_signatureLength bytes',
      );
    }

    // Wrap the raw public key bytes in the type package:cryptography
    // expects, then let it do the actual Ed25519 verification math.
    final simplePublicKey = SimplePublicKey(
      publicKey,
      type: KeyPairType.ed25519,
    );

    return _algorithm.verify(
      message,
      signature: Signature(signature, publicKey: simplePublicKey),
    );
  }

  /// Compares two byte lists for equality.
  ///
  /// Public keys are not sensitive, so a plain (non constant-time)
  /// comparison is sufficient here; only [privateKey]/seed material
  /// needs that extra care, and this method never touches it.
  static bool _bytesEqual(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Deliberately omits [privateKey] to avoid accidental leaks via
  /// logging, debugging, or error messages.
  @override
  String toString() => 'SolanaKeypair(publicKey: ${publicKey.length} bytes, '
      'privateKey: <redacted>)';
}
