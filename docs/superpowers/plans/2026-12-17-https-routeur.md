# Connexion HTTPS au routeur — Plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal :** HTTPS optionnel par routeur, avec certificat retenu à la première connexion (pinning SHA-256).

**Architecture :** deux colonnes `routers` (v16) ; `MikroTikRestClient.fromRouter` devient le seul point de construction et vérifie l'empreinte dans `badCertificateCallback` ; une nouvelle `RouterRemoteDatasource` relève l'empreinte, utilisée par `RoutersRepositoryImpl` à l'ajout/modification ; le formulaire gagne un interrupteur HTTPS et une section certificat.

**Tech Stack :** Flutter desktop Windows, Dio 5.10 (`package:dio/io.dart`), `crypto` (déjà en dépendance), sqflite_common_ffi, flutter_bloc.

**Spec :** [docs/superpowers/specs/2026-12-17-https-routeur-design.md](../specs/2026-12-17-https-routeur-design.md)

## Global Constraints

- Empreinte = SHA-256 du certificat DER, **hex minuscule sans séparateur** (64 caractères).
- Vérification **uniquement** dans `HttpClient.badCertificateCallback` (pendant la poignée de main TLS) — jamais `IOHttpClientAdapter.validateCertificate`, appelé après l'envoi de la requête (le Basic Auth serait déjà parti).
- Messages exacts : `'Le certificat du routeur a changé'` (empreinte différente), `'Certificat du routeur non enregistré'` (HTTPS sans empreinte hors relevé).
- Ports par défaut : HTTP `80`, HTTPS `443`.
- DB `_dbVersion = 16` ; `_onCreate` aligné ; CLAUDE.md « Current version: **16** ».
- Conventions CLAUDE.md : repository via `ErrorMapper.guard`, datasources lèvent des exceptions typées, un composant visuel distinct = un fichier.
- Commits sur `main`, messages conventionnels en français, **sans** ligne `Co-Authored-By`.

## Review Focus

1. **Base existante en v15** : après mise à jour, les routeurs existants restent en HTTP (`use_https = 0`, empreinte NULL) et se connectent comme avant → vérification manuelle Task 1 step 6.
2. **Certificat renouvelé** : message « Le certificat du routeur a changé », puis « Oublier le certificat » + Enregistrer relève le nouveau → tests Task 2 (`empreinte différente`) et Task 4 (`update https sans empreinte relève`).
3. **HTTPS coché mais `www-ssl` désactivé** : erreur de connexion habituelle (`Connexion impossible…`), pas un message de certificat → test Task 2 `port fermé`.
4. **HTTPS décoché puis recoché** : l'empreinte est effacée au décochage, donc relevée à nouveau → test Task 5.
5. **Modifier le seul nom d'un routeur HTTPS** : aucun appel réseau, empreinte conservée → test Task 4.

---

### Task 1 : Modèle et migration

**Files :**
- Modify : `lib/core/models/router.dart`
- Modify : `lib/core/database/database_helper.dart` (`_dbVersion`, `_onUpgrade`, `_onCreate` table `routers`)
- Modify : `CLAUDE.md` (version DB)
- Test : `test/core/models/router_test.dart`

**Interfaces :**
- Produces : `MikroTikRouter.useHttps` (`bool`, défaut `false`), `MikroTikRouter.certFingerprint` (`String?`, défaut `null`), `static int defaultPortFor(bool useHttps)` (80 / 443), `static const int defaultHttpsPort = 443`. `copyWith` gagne `bool? useHttps`, `String? certFingerprint`, `bool clearCertFingerprint = false`. Colonnes `use_https`, `cert_fingerprint`.

- [ ] **Step 1 : Tests qui échouent** (ajouter à `router_test.dart`)

```dart
test('toMap / fromMap conservent useHttps et certFingerprint', () {
  final r = router.copyWith(useHttps: true, certFingerprint: 'ab' * 32);
  final back = MikroTikRouter.fromMap({...r.toMap(), 'id': 1});
  expect(back.useHttps, isTrue);
  expect(back.certFingerprint, 'ab' * 32);
});

test('fromMap sans les nouvelles colonnes → HTTP sans empreinte', () {
  final back = MikroTikRouter.fromMap({'id': 1, 'name': 'S', 'ip': '1.1.1.1', 'port': 80, 'username': 'a', 'password': 'p'});
  expect(back.useHttps, isFalse);
  expect(back.certFingerprint, isNull);
});

test('useHttps et certFingerprint participent à l égalité', () {
  expect(router.copyWith(useHttps: true), isNot(router));
  expect(router.copyWith(certFingerprint: 'x'), isNot(router));
});

test('clearCertFingerprint remet l empreinte à null', () {
  expect(router.copyWith(certFingerprint: 'x').copyWith(clearCertFingerprint: true).certFingerprint, isNull);
});

test('defaultPortFor', () {
  expect(MikroTikRouter.defaultPortFor(false), 80);
  expect(MikroTikRouter.defaultPortFor(true), 443);
});
```

- [ ] **Step 2 :** `flutter test test/core/models/router_test.dart` → FAIL (paramètres inconnus).
- [ ] **Step 3 : Implémenter le modèle.** `use_https` stocké en `0/1` ; `certFingerprint` dans `props` via `List<Object?>` ; `toString` ajoute `useHttps` et `certFingerprint` (pas secrets), garde `password: ***`.
- [ ] **Step 4 : Migration.** `_dbVersion = 16` ; bloc `if (oldVersion < 16)` avec `ALTER TABLE routers ADD COLUMN use_https INTEGER NOT NULL DEFAULT 0` et `ALTER TABLE routers ADD COLUMN cert_fingerprint TEXT` ; mêmes colonnes dans `_onCreate`. CLAUDE.md : version 16.
- [ ] **Step 5 :** `flutter analyze` → No issues ; `flutter test` → All tests passed.
- [ ] **Step 6 : Vérification manuelle (Review Focus 1).** `flutter run -d windows` sur la base existante : les routeurs se chargent et se connectent en HTTP.
- [ ] **Step 7 : Commit** `feat(routers): colonnes use_https et cert_fingerprint (DB v16)`

---

### Task 2 : Client HTTPS avec pinning

**Files :**
- Modify : `lib/core/mikrotik/mikrotik_rest_client.dart`
- Create : `test/fixtures/tls/cert.pem`, `test/fixtures/tls/key.pem` (certificat auto-signé de test, CN=127.0.0.1)
- Test : `test/core/mikrotik/mikrotik_rest_client_test.dart`

**Interfaces :**
- Consumes : `MikroTikRouter.useHttps`, `certFingerprint` (Task 1).
- Produces :
  - `factory MikroTikRestClient.fromRouter(MikroTikRouter router, {bool trustOnFirstUse = false})`
  - `String? get presentedFingerprint` — empreinte du certificat vu pendant la poignée de main (renseignée quand le callback est appelé).
  - `static String fingerprintOf(List<int> der)` — SHA-256 hex minuscule.
  - Le constructeur nommé existant reste privé ou disparaît : `fromRouter` est le seul point d'entrée public.

Règle du callback (HTTPS uniquement) :

```
presentedFingerprint = fingerprintOf(cert.der)
si router.certFingerprint == null → accepter ssi trustOnFirstUse
sinon → accepter ssi presentedFingerprint == router.certFingerprint
```

`_toMikroTikException` : `DioExceptionType.badCertificate` → `'Certificat du routeur non enregistré'` si `certFingerprint == null`, sinon `'Le certificat du routeur a changé'`.

- [ ] **Step 1 : Générer la fixture** (Git Bash, une fois, puis commitée) :

```bash
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=127.0.0.1" \
  -keyout test/fixtures/tls/key.pem -out test/fixtures/tls/cert.pem
```

- [ ] **Step 2 : Tests qui échouent.** Serveur local `HttpServer.bindSecure('127.0.0.1', 0, SecurityContext()..useCertificateChain(cert)..usePrivateKey(key))` répondant `{"name":"Test"}` sur `/rest/system/identity` ; un `HttpServer.bind` simple pour HTTP. Empreinte attendue calculée dans le test depuis le DER de `cert.pem` (décoder le bloc base64 entre les lignes `-----BEGIN/END CERTIFICATE-----`).

```dart
test('http : interroge le routeur en clair', ...);                 // get('/system/identity') == [{'name': 'Test'}]
test('https + empreinte identique : accepte', ...);
test('https + empreinte différente : refuse avec le bon message', () async {
  // certFingerprint: '00' * 32
  expect(() => client.get('/system/identity'),
      throwsA(isA<MikroTikException>().having((e) => e.message, 'message', 'Le certificat du routeur a changé')));
});
test('https sans empreinte, hors relevé : refuse', ...);           // message 'Certificat du routeur non enregistré'
test('https sans empreinte, trustOnFirstUse : accepte et expose l empreinte', ...); // presentedFingerprint == attendue
test('https vers un port fermé : erreur de connexion, pas de certificat', ...);     // message startsWith 'Connexion impossible'
```

- [ ] **Step 3 :** `flutter test test/core/mikrotik/mikrotik_rest_client_test.dart` → FAIL (`fromRouter` inexistant).
- [ ] **Step 4 : Implémenter.** Schéma `https`/`http` dans `baseUrl` ; en HTTPS, `_dio.httpClientAdapter = IOHttpClientAdapter(createHttpClient: () => HttpClient()..badCertificateCallback = ...)` ; `fingerprintOf` via `sha256.convert(der).toString()`.
- [ ] **Step 5 :** test du fichier → PASS ; `flutter analyze` → No issues (les appelants cassés sont corrigés en Task 3 : faire Task 3 avant de relancer toute la suite, ou garder temporairement le constructeur public).
- [ ] **Step 6 : Commit** `feat(mikrotik): HTTPS avec empreinte de certificat retenue`

---

### Task 3 : Un seul point de construction du client

**Files :**
- Modify : `lib/features/active_sessions/data/datasources/active_session_remote_datasource.dart`
- Modify : `lib/features/hotspot/data/datasources/hotspot_remote_datasource.dart`
- Modify : `lib/features/profiles/data/datasources/profile_remote_datasource.dart`
- Modify : `lib/features/vouchers/data/datasources/voucher_remote_datasource.dart`
- Modify : `lib/core/mikrotik/mikrotik_rest_client.dart` (rendre le constructeur nommé privé `_` si gardé public en Task 2)

**Interfaces :**
- Consumes : `MikroTikRestClient.fromRouter(router)` (Task 2).

- [ ] **Step 1 :** Remplacer chaque `MikroTikRestClient(ip: router.ip, port: …, username: …, password: …)` par `MikroTikRestClient.fromRouter(router)` (pas dans `routers_repository_impl.dart`, traité en Task 4).
- [ ] **Step 2 :** `grep -rn "MikroTikRestClient(" lib` → aucune occurrence hors `mikrotik_rest_client.dart` et `routers_repository_impl.dart`.
- [ ] **Step 3 :** `flutter analyze` → No issues ; `flutter test` → All tests passed.
- [ ] **Step 4 : Commit** `refactor(mikrotik): construction du client via fromRouter partout`

---

### Task 4 : Relevé de l'empreinte à l'ajout et à la modification

**Files :**
- Create : `lib/features/routers/data/datasources/router_remote_datasource.dart`
- Modify : `lib/features/routers/data/repositories/routers_repository_impl.dart`
- Modify : `lib/core/di/modules/routers_module.dart`
- Test : `test/features/routers/data/routers_repository_impl_test.dart`

**Interfaces :**
- Consumes : `fromRouter(router, trustOnFirstUse: true)`, `presentedFingerprint` (Task 2) ; `copyWith(certFingerprint:)` (Task 1).
- Produces :
  - `abstract class RouterRemoteDatasource { Future<({String identity, String? fingerprint})> identify(MikroTikRouter router); }` + `RouterRemoteDatasourceImpl` (appelle `/system/identity` avec `trustOnFirstUse: router.useHttps && router.certFingerprint == null`, ferme le client dans un `finally`, laisse remonter `MikroTikException`).
  - `RoutersRepositoryImpl(RouterLocalDatasource local, RouterRemoteDatasource remote)`.

Règles du repository (toutes via `ErrorMapper.guard`) :
- `create` : `identify` ; si `useHttps && certFingerprint == null` → enregistrer avec `certFingerprint: fingerprint` ; puis `addRouter`.
- `update` : seulement si `useHttps && certFingerprint == null` → `identify` + empreinte ; sinon **aucun appel réseau** ; puis `updateRouter`.
- `testConnection` : `identify` → `identity`.
- Supprime les try/catch manuels et le `throw StateError('unreachable')`.

- [ ] **Step 1 : Tests qui échouent** — base en mémoire (DDL `routers` v16 recopié) + `_FakeRemote` qui compte ses appels et renvoie `(identity: 'R', fingerprint: 'cd' * 32)` :

```dart
test('create https sans empreinte → enregistré avec l empreinte relevée', ...); // certFingerprint == 'cd'*32, ligne en base idem
test('create http → identify appelé, empreinte null', ...);
test('update https sans empreinte → relève et enregistre', ...);              // Review Focus 2
test('update https avec empreinte → aucun appel réseau, empreinte gardée', ...); // remote.calls == 0 (Review Focus 5)
test('create : échec de identify → MikroTikFailure, rien en base', ...);
```

- [ ] **Step 2 :** `flutter test test/features/routers` → FAIL.
- [ ] **Step 3 : Implémenter** datasource, repository, DI (`registerLazySingleton<RouterRemoteDatasource>(() => const RouterRemoteDatasourceImpl())`, `RoutersRepositoryImpl(sl(), sl())`).
- [ ] **Step 4 :** `flutter analyze` → No issues ; `flutter test` → All tests passed ; `grep -rn "MikroTikRestClient(" lib` → seulement `mikrotik_rest_client.dart`.
- [ ] **Step 5 : Commit** `feat(routers): releve l empreinte du certificat a l ajout et a la modification`

---

### Task 5 : Formulaire

**Files :**
- Modify : `lib/features/routers/presentation/widgets/add_router_dialog.dart`
- Create : `lib/features/routers/presentation/widgets/router_certificate_section.dart`
- Test : `test/features/routers/presentation/router_certificate_section_test.dart`, ajout dans `test/core/models/router_test.dart`

**Interfaces :**
- Consumes : `defaultPortFor`, `useHttps`, `certFingerprint` (Task 1).
- Produces :
  - `static int portAfterProtocolChange(int currentPort, bool useHttps)` dans `MikroTikRouter` : si `currentPort == defaultPortFor(!useHttps)` → `defaultPortFor(useHttps)`, sinon `currentPort`.
  - `RouterCertificateSection({required String fingerprint, required VoidCallback? onForget})` : affiche `Certificat : ` + 16 premiers caractères en majuscules groupés par 2 avec `:` + `…`, et un `TextButton('Oublier le certificat')`.

Dialogue : `SwitchListTile('Connexion HTTPS')` sous le nom ; état local `_useHttps`, `_certFingerprint`. Décocher HTTPS → `_certFingerprint = null` (Review Focus 4). Section certificat affichée seulement si `_isEditing && _useHttps && _certFingerprint != null`. `_submit` construit le routeur avec `useHttps: _useHttps, certFingerprint: _certFingerprint`.

- [ ] **Step 1 : Tests qui échouent**

```dart
// router_test.dart
test('portAfterProtocolChange bascule seulement les ports par défaut', () {
  expect(MikroTikRouter.portAfterProtocolChange(80, true), 443);
  expect(MikroTikRouter.portAfterProtocolChange(443, false), 80);
  expect(MikroTikRouter.portAfterProtocolChange(8443, false), 8443);
});

// router_certificate_section_test.dart
testWidgets('affiche l empreinte abrégée', ...);   // find.text('Certificat : AB:CD:AB:CD:AB:CD:AB:CD…') pour 'abcd'*16
testWidgets('Oublier le certificat appelle onForget', ...);
```

- [ ] **Step 2 :** tests → FAIL.
- [ ] **Step 3 : Implémenter** helper, widget, intégration dans le dialogue.
- [ ] **Step 4 :** `flutter analyze` → No issues ; `flutter test` → All tests passed.
- [ ] **Step 5 : Vérification manuelle** (`flutter run -d windows`) : interrupteur → port 80↔443 ; ajout d'un routeur HTTPS réel → connexion OK ; décocher/recocher puis enregistrer → empreinte relevée de nouveau.
- [ ] **Step 6 : Commit** `feat(routers): option HTTPS et gestion du certificat dans le formulaire`
