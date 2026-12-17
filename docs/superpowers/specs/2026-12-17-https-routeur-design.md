# Connexion HTTPS au routeur MikroTik — design

## Pourquoi

Le client REST parle aujourd'hui en HTTP + Basic Auth : le mot de passe admin
du routeur circule en clair sur le LAN. On ajoute une option HTTPS (service
RouterOS `www-ssl`) par routeur.

## Objectifs / non-objectifs

- Objectif : HTTPS optionnel par routeur, chiffré **et** protégé contre
  l'usurpation du routeur.
- Objectif : les routeurs existants continuent de fonctionner en HTTP sans
  intervention.
- Non-objectif : configurer `www-ssl` ou générer le certificat sur le routeur
  (prérequis côté RouterOS).
- Anti-objectif : accepter n'importe quel certificat en HTTPS (chiffrement
  sans authentification — un poste du LAN pourrait se faire passer pour le
  routeur).

## Approches

Choix utilisateur sur la vérification du certificat (les MikroTik utilisent
presque toujours un certificat auto-signé) :

1. **Retenir le certificat à la première connexion (TOFU / pinning)** — retenu.
2. Accepter tout certificat — écarté (anti-objectif ci-dessus).
3. Certificats valides uniquement — écarté, inutilisable sur un LAN.

Mise en œuvre du pinning :

- **Empreinte SHA-256 vérifiée dans `badCertificateCallback`** (adaptateur
  `IOHttpClientAdapter` de Dio) — retenu.
- Faire confiance au certificat via `SecurityContext` — écarté : le certificat
  MikroTik porte rarement l'IP, la vérification de nom échouerait quand même.

## Design

- **Base (v16)** : `routers.use_https INTEGER NOT NULL DEFAULT 0`,
  `routers.cert_fingerprint TEXT` (NULL par défaut). Migration `oldVersion < 16`
  + `_onCreate` aligné.
- **Modèle** : `MikroTikRouter.useHttps` (bool), `certFingerprint` (String?),
  dans `toMap`/`fromMap`/`copyWith`/`props`/`toString` (l'empreinte n'est pas
  un secret).
- **Client** : `MikroTikRestClient.fromRouter(router)`, seul point de
  construction (remplace les ~10 constructions manuelles). Schéma `https` si
  `useHttps`. En HTTPS, `badCertificateCallback` accepte uniquement un
  certificat dont l'empreinte SHA-256 (DER, hex) égale `certFingerprint` ;
  sinon `MikroTikException('Le certificat du routeur a changé')`.
- **Première connexion** : le test de connexion d'un routeur HTTPS sans
  empreinte accepte le certificat, relève son empreinte et la renvoie pour
  qu'elle soit enregistrée. Fait à l'ajout, et en modification uniquement si
  le routeur passe en HTTPS ou si l'empreinte a été effacée.
- **Formulaire** : interrupteur HTTPS ; il bascule le port 80 ↔ 443 tant que
  le port est à la valeur par défaut de l'autre mode. En modification,
  affichage de l'empreinte (abrégée) et bouton « Oublier le certificat »
  (renouvellement légitime → oublier, puis enregistrer).
- **Tests** : modèle et migration, choix du schéma, refus d'une empreinte
  différente, relevé de l'empreinte à l'ajout.

## Choix laissés au constructeur (validés comme tels)

- Empreinte acceptée silencieusement à la première connexion, sans écran de
  confirmation.
- Changer IP ou port conserve l'empreinte.
- Un certificat valide pour Windows (cas rare) est accepté normalement, le
  callback n'étant appelé que pour un certificat refusé.
