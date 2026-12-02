[![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-teal.svg)](https://opensource.org/licenses/Apache-2.0)
[![Dart](https://img.shields.io/badge/Dart-3.x-teal.svg)](https://dart.dev)
[![Flutter](https://img.shields.io/badge/Flutter-3.x-blue.svg)](https://flutter.dev)
[![CI](https://github.com/nemorixgroup/solana-flutter-sdk/actions/workflows/ci.yml/badge.svg)](https://github.com/nemorixgroup/solana-flutter-sdk/actions)
[![Status](https://img.shields.io/badge/Status-Phase_1_In_Progress-blue.svg)](https://github.com/nemorixgroup/solana-flutter-sdk/blob/main)

**English** | [Español](README.es.md)

# solana_flutter_sdk

A native Flutter/Dart SDK for Solana payments.
Pure Dart · No platform channels · Apache 2.0 · pub.dev

> **Status: Early Development** - API is not stable.  
> Phase 1 (Cryptographic fundamentals) in progress. See
> [CHANGELOG.md](CHANGELOG.md) for details.

Built to be an **open, payments-focused Solana SDK**: Solana Pay
(Transfer & Transaction Requests) and Subscriptions & Allowances
(Solana's native recurring-payment primitive), built entirely from
official specs; no dependency on third-party Solana Dart packages.

**solana_flutter_sdk** published on pub.dev [here](https://pub.dev/packages/solana_flutter_sdk)

## Roadmap (v1.0.0)

| Phase | Focus | Version | Status |
|-------|-------|---------|--------|
| 1 | Cryptographic fundamentals (Ed25519) | `0.1.0-dev` | 🔄 In progress |
| 2 | Addresses & encoding (Base58, PDA, ATA) | `0.2.0-dev` | ⏳ Planned |
| 3 | RPC connection layer (HTTP + WebSocket) | `0.3.0-dev` | ⏳ Planned |
| 4 | Transaction construction & signing (legacy + v0) | `0.4.0-dev` | ⏳ Planned |
| 5 | System Program & core token operations | `0.5.0-dev` | ⏳ Planned |
| 6 | Solana Pay: Transfer Request | `0.6.0-dev` | ⏳ Planned |
| 7 | Solana Pay: Transaction Request | `0.7.0-dev` | ⏳ Planned |
| 8 | Subscriptions & Allowances: Delegations | `0.8.0-dev` | ⏳ Planned |
| 9 | Subscriptions & Allowances: Plans | `0.9.0-dev` | ⏳ Planned |
| 10 | Error handling, test suite & v1.0.0 close-out | `1.0.0` | ⏳ Planned |

Deferred to a post-v1.0.0 extended version (documented, not
lost): Token-2022 Confidential extensions, generic Transfer Hook
account resolution, and Address Lookup Table creation/management.

## Documentation & Knowledge Base

This SDK is built on top of the [Solana Knowledge Base](https://github.com/nemorixgroup/Solana-Knowledge-Base), an in-depth guide to the Solana blockchain covering architecture, transactions RPC, Solana Pay, and the development ecosystem. Recommended
reading before diving into the SDK internals.

Every implementation decision behind this SDK - library choices,
encoding standards, verification against official specs - is
documented in [docs-sdk/](https://github.com/nemorixgroup/Solana-Knowledge-Base/tree/main/docs-sdk).


## Installation

```yaml
# pubspec.yaml
dependencies:
  solana_flutter_sdk: ^0.0.6-dev
```

```bash
flutter pub get
```

## Quick Start

```dart
import 'package:solana_flutter_sdk/solana_flutter_sdk.dart';

// Generate a brand-new, random Ed25519 keypair. Each call produces a
// different keypair, drawn from a cryptographically secure random
// source.
final keypair = await SolanaKeypair.generate();
print(keypair.publicKey.length); // 32
```

```dart
// Restore a keypair deterministically from a previously saved seed.
// The same 32-byte seed always produces the same keypair, and
// therefore the same address.
final restored = await SolanaKeypair.fromSeed(keypair.privateKey);
print(restored.publicKey); // same bytes as keypair.publicKey
```

```dart
import 'dart:typed_data';

// Import a keypair from Solana's 64-byte secretKey format (seed +
// public key concatenated), the same shape used by the Solana CLI's
// id.json and by @solana/web3.js's Keypair.secretKey.
final secretKeyBytes = Uint8List(64)
  ..setRange(0, 32, keypair.privateKey)
  ..setRange(32, 64, keypair.publicKey);
final imported = await SolanaKeypair.fromSecretKey(secretKeyBytes);
print(imported.publicKey.length); // 32
```

```dart
// Sign a message, then verify it using only the public key. This is
// the common case, since verifying someone else's signature never
// needs a private key.
final message = Uint8List.fromList('Hello, Solana!'.codeUnits);
final signature = await keypair.sign(message);
final isValid = await SolanaKeypair.verifySignature(
  keypair.publicKey,
  message,
  signature,
);
print(isValid); // true
```

### BIP-39 Mnemonic (v0.0.5-dev)

Generate a new mnemonic, restore an existing one, and derive the BIP-39 seed.

```dart
import 'package:solana_flutter_sdk/src/crypto/bip39/bip39_mnemonic.dart';

// Generate a new 12-word mnemonic (the same default solana-keygen uses).
final mnemonic = await Bip39Mnemonic.generate();
print(mnemonic.phrase);

// Restore an existing mnemonic; its checksum is validated automatically.
final restored = await Bip39Mnemonic.fromPhrase(savedPhrase);

// Derive the 64-byte BIP-39 seed (optionally with a passphrase).
final seed = await restored.toSeed();
final seedWithPassphrase = await restored.toSeed(passphrase: 'my-passphrase');
```

### SLIP-0010 Derivation (v0.0.6-dev)

Derive a real Solana keypair directly from a mnemonic, following Solana's standard derivation convention.

```dart
import 'package:solana_flutter_sdk/src/crypto/bip39/bip39_mnemonic.dart';
import 'package:solana_flutter_sdk/src/crypto/solana_keypair.dart';

final mnemonic = await Bip39Mnemonic.generate();

// Uses Solana's default path, m/44'/501'/0'/0'.
final keypair = await SolanaKeypair.fromMnemonic(mnemonic);

// A different account from the same mnemonic.
final secondAccount = await SolanaKeypair.fromMnemonic(
  mnemonic,
  derivationPath: "m/44'/501'/1'/0'",
);
```

## Contributing

The SDK is not ready for external contributions yet.
Follow this repository for updates; contributions will
be welcome starting with v1.0.0.

See [CONTRIBUTING.md](CONTRIBUTING.md) for future guidelines.

## License

Licensed under [Apache 2.0](LICENSE).

## For LATAM developers

This SDK is being developed with native support for the region in mind:

- Bilingual documentation (English / Spanish) from the very first module.
- Part of Nemorix Group's SDK ecosystem for financial infrastructure
  in LATAM (Hedera, Avalanche, XRPL).
- Developed by [Nemorix Group](https://nemorixpay.com), Ohio, USA.

Follow us for updates: **sdks@nemorixpay.com**

## Support This Project

If this SDK is useful to you or your team, consider supporting its
development. Every contribution helps cover infrastructure,
documentation, and the time invested in building and maintaining this
open source tool for the Solana and Flutter community. Thank you!

[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20A%20Coffee-Support-FFDD00?logo=buy-me-a-coffee&logoColor=black)](https://buymeacoffee.com/nemorixgroupllc)
[![Sponsor](https://img.shields.io/badge/Sponsor-GitHub-EA4AAA?logo=github-sponsors&logoColor=white)](https://github.com/sponsors/nemorixgroup)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-Support-FF5E5B?logo=ko-fi&logoColor=white)](https://ko-fi.com/nemorixgroupllc)

---

Built by [Nemorix Group](https://nemorixpay.com) · Apache 2.0
