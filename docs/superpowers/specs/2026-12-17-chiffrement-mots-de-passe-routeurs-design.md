# Chiffrement des mots de passe routeurs — design

## Pourquoi

`routers.password` contient le mot de passe admin de chaque routeur en
clair : une simple copie de `aminci.db` donne l'accès admin à tous les
routeurs. Le mot de passe doit rester récupérable (Basic Auth), donc chiffré
et non haché.

## Objectifs / non-objectifs

- Objectif : plus aucun mot de passe routeur en clair dans la base.
- Objectif : rien à saisir ni à stocker pour l'utilisateur (pas de mot de
  passe maître, pas de clé dans un fichier).
- Non-objectif : mots de passe des vouchers (imprimés pour les clients) et
  des utilisateurs (déjà hachés).
- Non-objectif : sauvegarde/restauration de la base entre comptes ou PC.

## Approches

Portée (choix utilisateur) : **liée au compte Windows** (DPAPI portée
utilisateur) — retenue. Portée PC écartée : tout compte local pourrait
déchiffrer.

Mise en œuvre (choix utilisateur) :

1. **DPAPI appelé directement via `dart:ffi`** — retenu : ~60 lignes, seule
   dépendance ajoutée `ffi` (déjà présente en transitif), la base reste la
   seule source de vérité.
2. Paquet `win32` — écarté : dépendance lourde pour deux fonctions.
3. Gestionnaire d'identification Windows (`flutter_secure_storage`) —
   écarté : deux stockages à synchroniser, plugin natif, migration plus
   délicate.

## Design

- **`SecretCipher`** (`lib/core/security/secret_cipher.dart`) :
  `String protect(String plain)`, `String? unprotect(String stored)`
  (`null` si indéchiffrable).
- **`DpapiSecretCipher`** (`lib/core/security/dpapi_secret_cipher.dart`) :
  `CryptProtectData` / `CryptUnprotectData` (crypt32), flag
  `CRYPTPROTECT_UI_FORBIDDEN`, portée utilisateur (pas de
  `CRYPTPROTECT_LOCAL_MACHINE`), entropie fixe propre à Aminci, libération
  des blobs par `LocalFree`. Format stocké : `dpapi:` + base64 du blob.
- **Datasources** : `RouterLocalDatasourceImpl` chiffre à l'écriture
  (insert/update) et déchiffre à la lecture ; `SetupLocalDatasource` chiffre
  le routeur inséré au setup. Une valeur sans préfixe `dpapi:` est lue telle
  quelle. Le reste de l'app manipule le mot de passe en clair en mémoire.
- **Migration v17** : chiffre les `routers.password` existants sans préfixe ;
  aucun changement de schéma.
- **Indéchiffrable** (autre compte Windows / autre PC) : mot de passe lu
  vide ; la connexion échoue ; l'utilisateur modifie le routeur et ressaisit
  le mot de passe (déjà obligatoire dans le formulaire).
- **DI** : `SecretCipher` enregistré dans le module core, injecté dans les
  deux datasources.
- **Tests** : aller-retour DPAPI réel, valeur corrompue → `null`, base sans
  mot de passe en clair après écriture, migration qui chiffre une ligne
  existante.

## Choix laissés au constructeur (validés comme tels)

- Mot de passe indéchiffrable lu vide, sans message dédié (la connexion
  échoue en « Identifiants incorrects »).
- Entropie fixe propre à Aminci : empêche un déchiffrement par simple appel
  DPAPI d'un autre programme, sans protéger contre qui lit le code d'Aminci.
