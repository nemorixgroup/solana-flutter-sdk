[![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-teal.svg)](https://opensource.org/licenses/Apache-2.0)
[![Dart](https://img.shields.io/badge/Dart-3.x-teal.svg)](https://dart.dev)
[![Flutter](https://img.shields.io/badge/Flutter-3.x-blue.svg)](https://flutter.dev)
[![CI](https://github.com/nemorixgroup/solana-flutter-sdk/actions/workflows/ci.yml/badge.svg)](https://github.com/nemorixgroup/solana-flutter-sdk/actions)
[![Status](https://img.shields.io/badge/Status-Phase_1_In_Progress-blue.svg)](https://github.com/nemorixgroup/solana-flutter-sdk/blob/main)

[English](README.md) | **Español**

# solana_flutter_sdk

Un SDK nativo de Flutter/Dart para pagos en Solana.
Pure Dart · Sin platform channels · Apache 2.0 · pub.dev

> **Estado: Desarrollo Temprano** - la API aun no es estable.  
> Fase 1 (Cryptographic fundamentals) en progreso. Ver
> [CHANGELOG.md](CHANGELOG.md) para mas detalles.

Construido para ser un **SDK de Solana abierto y enfocado en
pagos**: Solana Pay (Transfer & Transaction Requests) y
Subscriptions & Allowances (la primitiva nativa de pagos recurrentes
de Solana), construido enteramente desde las specs oficiales; sin
dependencia de paquetes Dart de terceros para Solana.

**solana_flutter_sdk** publicado en pub.dev [aquí](https://pub.dev/packages/solana_flutter_sdk)

## Roadmap (v1.0.0)

| Fase | Enfoque | Versión | Estado |
|------|---------|---------|--------|
| 1 | Fundamentos criptográficos (Ed25519) | `0.1.0-dev` | 🔄 En progreso |
| 2 | Direcciones y encoding (Base58, PDA, ATA) | `0.2.0-dev` | ⏳ Planeado |
| 3 | Capa de conexión RPC (HTTP + WebSocket) | `0.3.0-dev` | ⏳ Planeado |
| 4 | Construcción y firma de transacciones (legacy + v0) | `0.4.0-dev` | ⏳ Planeado |
| 5 | System Program y operaciones core de tokens | `0.5.0-dev` | ⏳ Planeado |
| 6 | Solana Pay: Transfer Request | `0.6.0-dev` | ⏳ Planeado |
| 7 | Solana Pay: Transaction Request | `0.7.0-dev` | ⏳ Planeado |
| 8 | Subscriptions & Allowances: Delegaciones | `0.8.0-dev` | ⏳ Planeado |
| 9 | Subscriptions & Allowances: Planes | `0.9.0-dev` | ⏳ Planeado |
| 10 | Manejo de errores, tests y cierre v1.0.0 | `1.0.0` | ⏳ Planeado |

Diferido para una versión extendida post-v1.0.0 (documentado, no
perdido): extensions "Confidential" de Token-2022, resolución
genérica de cuentas de Transfer Hook, y creación/gestión de Address
Lookup Tables.

## Documentacion y Knowledge Base

Este SDK esta construido sobre la [Solana Knowledge Base](https://github.com/nemorixgroup/Solana-Knowledge-Base), una guia detallada de la blockchain de Solana que cubre arquitectura, transacciones RPC, Solana Pay y el ecosistema de desarrollo. Lectura
recomendada antes de entrar a los detalles internos del SDK.

Cada decisión de implementación detrás de este SDK, incluyendo la elección de bibliotecas, los estándares de codificación y la verificación con respecto a las especificaciones oficiales, está documentada en [docs-sdk/](https://github.com/nemorixgroup/Solana-Knowledge-Base/tree/main/docs-sdk).

## Instalación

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

// Genera un nuevo par de llaves Ed25519 aleatorio. Cada llamada
// produce un par de llaves distinto, usando una fuente aleatoria
// criptográficamente segura.
final keypair = await SolanaKeypair.generate();
print(keypair.publicKey.length); // 32
```

```dart
// Restaura un par de llaves de forma determinística a partir de una
// seed guardada previamente. La misma seed de 32 bytes siempre
// produce el mismo par de llaves, y por lo tanto la misma dirección.
final restored = await SolanaKeypair.fromSeed(keypair.privateKey);
print(restored.publicKey); // mismos bytes que keypair.publicKey
```

```dart
import 'dart:typed_data';

// Importa un par de llaves desde el formato secretKey de 64 bytes de
// Solana (seed + llave pública concatenadas), el mismo formato que
// usa el id.json del Solana CLI y Keypair.secretKey de
// @solana/web3.js.
final secretKeyBytes = Uint8List(64)
  ..setRange(0, 32, keypair.privateKey)
  ..setRange(32, 64, keypair.publicKey);
final imported = await SolanaKeypair.fromSecretKey(secretKeyBytes);
print(imported.publicKey.length); // 32
```

```dart
// Firma un mensaje y luego verifícalo usando solo la llave pública.
// Este es el caso común, ya que verificar la firma de otra persona
// nunca necesita una llave privada.
final message = Uint8List.fromList('Hello, Solana!'.codeUnits);
final signature = await keypair.sign(message);
final isValid = await SolanaKeypair.verifySignature(
  keypair.publicKey,
  message,
  signature,
);
print(isValid); // true
```

### Mnemónico BIP-39 (v0.0.5-dev)

Genera un nuevo mnemónico, restaura uno existente, y deriva el seed BIP-39.

```dart
import 'package:solana_flutter_sdk/src/crypto/bip39/bip39_mnemonic.dart';

// Genera un nuevo mnemónico de 12 palabras (el mismo valor por defecto que usa solana-keygen).
final mnemonic = await Bip39Mnemonic.generate();
print(mnemonic.phrase);

// Restaura un mnemónico existente; su checksum se valida automáticamente.
final restored = await Bip39Mnemonic.fromPhrase(savedPhrase);

// Deriva el seed BIP-39 de 64 bytes (opcionalmente con passphrase).
final seed = await restored.toSeed();
final seedWithPassphrase = await restored.toSeed(passphrase: 'mi-passphrase');
```

### Derivación SLIP-0010 (v0.0.6-dev)

Deriva un keypair real de Solana directamente desde un mnemónico, siguiendo la convención estándar de derivación de Solana.

```dart
import 'package:solana_flutter_sdk/src/crypto/bip39/bip39_mnemonic.dart';
import 'package:solana_flutter_sdk/src/crypto/solana_keypair.dart';

final mnemonic = await Bip39Mnemonic.generate();

// Usa el path por defecto de Solana, m/44'/501'/0'/0'.
final keypair = await SolanaKeypair.fromMnemonic(mnemonic);

// Una cuenta distinta desde el mismo mnemónico.
final secondAccount = await SolanaKeypair.fromMnemonic(
  mnemonic,
  derivationPath: "m/44'/501'/1'/0'",
);
```

## Contribuciones

El SDK aun no esta listo para contribuciones externas.
Sigue este repositorio para actualizaciones; las contribuciones
seran bienvenidas a partir de la v1.0.0.

Ver [CONTRIBUTING.md](CONTRIBUTING.md) para futuras guias.

## Licencia

Licenciado bajo [Apache 2.0](LICENSE).

## Para desarrolladores en LATAM

Este SDK esta siendo desarrollado con soporte nativo para la region:

- Documentacion bilingue (español / ingles) desde el primer modulo.
- Parte del ecosistema de SDKs de Nemorix Group para infraestructura
  financiera en LATAM (Hedera, Avalanche, XRPL).
- Desarrollado por [Nemorix Group](https://nemorixpay.com), Ohio, USA.

Siguenos para actualizaciones: **sdks@nemorixpay.com**

## Apoya este proyecto

Si este SDK te resulta util a ti o a tu equipo, considera apoyar su
desarrollo. Cada contribucion ayuda a cubrir infraestructura,
documentacion y el tiempo invertido en construir y mantener esta
herramienta open source para la comunidad de Solana y Flutter. Gracias!

[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20A%20Coffee-Support-FFDD00?logo=buy-me-a-coffee&logoColor=black)](https://buymeacoffee.com/nemorixgroupllc)
[![Sponsor](https://img.shields.io/badge/Sponsor-GitHub-EA4AAA?logo=github-sponsors&logoColor=white)](https://github.com/sponsors/nemorixgroup)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-Support-FF5E5B?logo=ko-fi&logoColor=white)](https://ko-fi.com/nemorixgroupllc)

---

Construido por [Nemorix Group](https://nemorixpay.com) · Apache 2.0
