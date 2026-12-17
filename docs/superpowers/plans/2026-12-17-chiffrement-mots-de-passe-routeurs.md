# Chiffrement des mots de passe routeurs — Plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal :** plus aucun mot de passe routeur en clair dans `aminci.db`, chiffré par DPAPI (portée compte Windows).

**Architecture :** une interface `SecretCipher` et son implémentation `DpapiSecretCipher` (FFI vers crypt32/kernel32) dans `lib/core/security/` ; les deux datasources qui écrivent/lisent `routers.password` chiffrent/déchiffrent ; une migration v17 chiffre l'existant.

**Tech Stack :** Flutter desktop Windows, `dart:ffi` + paquet `ffi` (allocation), sqflite_common_ffi, get_it.

**Spec :** [docs/superpowers/specs/2026-12-17-chiffrement-mots-de-passe-routeurs-design.md](../specs/2026-12-17-chiffrement-mots-de-passe-routeurs-design.md)

## Global Constraints

- Format stocké : `dpapi:` + base64 (standard) du blob DPAPI.
- DPAPI portée utilisateur : flags `CRYPTPROTECT_UI_FORBIDDEN` (`0x1`) uniquement, jamais `CRYPTPROTECT_LOCAL_MACHINE`.
- Entropie fixe : octets UTF-8 de `'aminci.router-password.v1'`.
- Mot de passe encodé en UTF-8 avant chiffrement.
- Indéchiffrable → `unprotect` renvoie `null` → mot de passe lu `''` (pas d'exception).
- Valeur sans préfixe `dpapi:` lue telle quelle.
- DB `_dbVersion = 17` ; CLAUDE.md « Current version: **17** ».
- `ffi` passe en dépendance directe (même contrainte que la version résolue dans `pubspec.lock`).
- Commits sur `main`, messages conventionnels en français, sans `Co-Authored-By`.

## Review Focus

1. **Base ouverte sous un autre compte** : valeur indéchiffrable → routeur chargé avec mot de passe vide, la liste des routeurs ne plante pas → test Task 2 `indéchiffrable → mot de passe vide`.
2. **Ligne encore en clair** (migration non passée, valeur insérée à la main) : lue telle quelle → test Task 2 `valeur sans préfixe lue telle quelle`.
3. **Migration rejouée / valeur déjà chiffrée** : pas de double chiffrement → test Task 3 `valeur déjà chiffrée inchangée`.
4. **Mot de passe vide ou avec accents** : aller-retour exact → tests Task 1.
5. **Setup initial** : le premier routeur est stocké chiffré → test Task 2 `setup stocke le mot de passe chiffré`.

---

### Task 1 : `SecretCipher` et DPAPI

**Files :**
- Create : `lib/core/security/secret_cipher.dart`, `lib/core/security/dpapi_secret_cipher.dart`
- Modify : `pubspec.yaml` (`ffi` direct), `lib/core/di/modules/core_module.dart`
- Test : `test/core/security/dpapi_secret_cipher_test.dart`

**Interfaces :**
- Produces :
  - `abstract interface class SecretCipher { String protect(String plain); String? unprotect(String stored); bool isProtected(String stored); }` — `isProtected` : la valeur porte le préfixe de ce cipher (DPAPI : `startsWith('dpapi:')`).
  - `class DpapiSecretCipher implements SecretCipher { const DpapiSecretCipher(); static const prefix = 'dpapi:'; }`
  - DI : `sl.registerLazySingleton<SecretCipher>(() => const DpapiSecretCipher())` dans `registerCoreModule`.

FFI : `final class DataBlob extends Struct { @Uint32() external int cbData; external Pointer<Uint8> pbData; }` ; `CryptProtectData` / `CryptUnprotectData` de `crypt32.dll` (`Int32 Function(Pointer<DataBlob>, Pointer<Utf16>, Pointer<DataBlob>, Pointer<Void>, Pointer<Void>, Uint32, Pointer<DataBlob>)`), `LocalFree` de `kernel32.dll` pour `out.pbData`. Retour `0` → échec. `unprotect` renvoie `null` si pas de préfixe valide, base64 invalide ou échec DPAPI.

- [ ] **Step 1 : Tests qui échouent**

```dart
const cipher = DpapiSecretCipher();

test('aller-retour', () => expect(cipher.unprotect(cipher.protect('s3cr3t')), 's3cr3t'));
test('aller-retour mot de passe vide', () => expect(cipher.unprotect(cipher.protect('')), ''));
test('aller-retour accents et emoji', () => expect(cipher.unprotect(cipher.protect('pässwörd✓🔑')), 'pässwörd✓🔑'));
test('format dpapi: + base64, sans le clair', () {
  final stored = cipher.protect('s3cr3t');
  expect(stored, startsWith('dpapi:'));
  expect(stored, isNot(contains('s3cr3t')));
  expect(() => base64.decode(stored.substring(6)), returnsNormally);
});
test('valeur corrompue → null', () => expect(cipher.unprotect('dpapi:AAAA'), isNull));
test('base64 invalide → null', () => expect(cipher.unprotect('dpapi:%%%'), isNull));
test('isProtected', () {
  expect(cipher.isProtected(cipher.protect('x')), isTrue);
  expect(cipher.isProtected('clair'), isFalse);
});
```

- [ ] **Step 2 :** `flutter test test/core/security` → FAIL (fichiers absents).
- [ ] **Step 3 : Implémenter** les deux fichiers, `ffi` dans `pubspec.yaml` (`flutter pub get`), enregistrement DI.
- [ ] **Step 4 :** `flutter analyze` → No issues ; `flutter test` → All tests passed.
- [ ] **Step 5 : Commit** `feat(security): chiffrement DPAPI des secrets (portée compte Windows)`

---

### Task 2 : Datasources

**Files :**
- Modify : `lib/features/routers/data/datasources/router_local_datasource.dart`, `lib/features/setup/data/datasources/setup_local_datasource.dart`, `lib/core/di/modules/routers_module.dart`, `lib/core/di/modules/setup_module.dart`
- Create : `test/helpers/fake_secret_cipher.dart`, `test/features/routers/data/router_local_datasource_test.dart`, `test/features/setup/data/setup_local_datasource_test.dart`
- Modify : `test/features/routers/data/routers_repository_impl_test.dart` (nouveau paramètre)

**Interfaces :**
- Consumes : `SecretCipher` (Task 1).
- Produces : `RouterLocalDatasourceImpl(Database db, SecretCipher cipher)`, `SetupLocalDatasourceImpl(Database db, SecretCipher cipher)`.
- `FakeSecretCipher({bool failing = false})` (test) : `protect(p) => 'fake:$p'` ; `isProtected(s) => s.startsWith('fake:')` ; `unprotect(s) => failing || !isProtected(s) ? null : s.substring(5)`.

Règle de lecture (`getRouters`) : `cipher.isProtected(v) ? (cipher.unprotect(v) ?? '') : v`.

- [ ] **Step 1 : Tests qui échouent** (base : `onCreate: DatabaseHelper.createSchema`, cipher : `FakeSecretCipher`)

```dart
// router_local_datasource_test.dart
test('addRouter stocke le mot de passe chiffré, getRouters le rend en clair', ...);
  // ligne brute : password == 'fake:s3cr3t' ; getRouters().single.password == 's3cr3t'
test('updateRouter stocke le mot de passe chiffré', ...);
test('indéchiffrable → mot de passe vide', ...);       // ligne brute 'fake:x', datasource avec FakeSecretCipher(failing: true) → password == ''
test('valeur sans préfixe lue telle quelle', ...);      // ligne brute 'clair' → password == 'clair'

// setup_local_datasource_test.dart
test('setup stocke le mot de passe chiffré', ...);      // ligne routers.password == 'fake:pw'
```

- [ ] **Step 2 :** `flutter test test/features/routers test/features/setup` → FAIL (constructeurs à 1 paramètre).
- [ ] **Step 3 : Implémenter** : chiffrement dans `addRouter`/`updateRouter` (sur une copie de `toMap()`), déchiffrement dans `getRouters` ; `create` du setup ; DI `RouterLocalDatasourceImpl(sl(), sl())`, `SetupLocalDatasourceImpl(sl(), sl())`.
- [ ] **Step 4 :** `flutter analyze` → No issues ; `flutter test` → All tests passed.
- [ ] **Step 5 : Commit** `feat(routers): mots de passe routeurs chiffrés en base`

---

### Task 3 : Migration v17

**Files :**
- Modify : `lib/core/database/database_helper.dart`, `CLAUDE.md`
- Test : `test/core/database/database_helper_test.dart`

**Interfaces :**
- Consumes : `DpapiSecretCipher` (Task 1) — instancié directement dans `upgradeSchema` (statique, hors DI).

Bloc `if (oldVersion < 17)` : pour chaque ligne `routers` dont `password` n'est pas `isProtected`, `UPDATE routers SET password = protect(password) WHERE id = ?`.

- [ ] **Step 1 : Tests qui échouent**

```dart
test('migration 16 → 17 chiffre les mots de passe existants', () async {
  // base createSchema, insert routers password 'clair', upgradeSchema(db, 16, 17)
  // ligne brute startsWith 'dpapi:' ; const DpapiSecretCipher().unprotect(ligne) == 'clair'
});
test('migration 16 → 17 : valeur déjà chiffrée inchangée', ...); // insert protect('x') ; après migration valeur identique
```

- [ ] **Step 2 :** `flutter test test/core/database` → FAIL.
- [ ] **Step 3 : Implémenter** le bloc, `_dbVersion = 17`, CLAUDE.md version 17.
- [ ] **Step 4 :** `flutter analyze` → No issues ; `flutter test` → All tests passed.
- [ ] **Step 5 : Vérification manuelle** (utilisateur) : lancer l'app sur la base existante → routeurs chargés, connexion OK ; ouvrir `aminci.db` avec un lecteur SQLite → `routers.password` commence par `dpapi:`.
- [ ] **Step 6 : Commit** `feat(db): migration v17, chiffrement des mots de passe routeurs existants`
