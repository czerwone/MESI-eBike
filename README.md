<p align="center">
  <img src="docs/figures/icon.png" alt="MESI eBike" width="200"/>
</p>

# MESI eBike — VAE connecté : relevé de mesures et exploitation par IA

Projet de Master 1 **Mécatronique, Énergie et Systèmes Intelligents (MESI)** — Université de Strasbourg, Faculté de Physique & d'Ingénierie.

**Auteurs :** Dylan Clavé, Ghislain Roig
**Encadrants :** Joël Fritsch, Pierre-Paul Zeil
**Année :** 2025–2026

> [!NOTE]
> **Transparence sur le développement :** Dans un souci de transparence, nous indiquons que l'application mobile iOS (Swift) a été développée en grande partie à l'aide d'outils de programmation assistée par intelligence artificielle (« vibe coding »). Le firmware ESP32 (C++), les scripts Python de rétro-ingénierie CAN et les scripts MATLAB ont été écrits manuellement. Nous assumons pleinement les choix techniques et architecturaux du projet, quelle que soit la méthode de production du code.

---

## Table des matières

- [Présentation](#présentation)
- [Matériel](#matériel)
- [Architecture du système](#architecture-du-système)
- [Rétro-ingénierie du bus CAN](#rétro-ingénierie-du-bus-can)
- [Module embarqué ESP32](#module-embarqué-esp32)
- [Application mobile iOS](#application-mobile-ios)
- [Stockage cloud Turso](#stockage-cloud-turso)
- [Analyse des résultats (MATLAB)](#analyse-des-résultats-matlab)
- [Structure du dépôt](#structure-du-dépôt)
- [Installation et utilisation](#installation-et-utilisation)
- [Perspectives](#perspectives)
- [Licence](#licence)
- [Citation](#citation)
- [Bibliographie](#bibliographie)

---

## Présentation

Ce projet développe une **interface de communication pour un Vélo à Assistance Électrique (VAE)** visant l'**optimisation énergétique par intelligence artificielle**. L'objectif final est de générer des conseils à l'utilisateur sur la manière d'exploiter les différents modes d'assistance du vélo en fonction de l'itinéraire à parcourir et de la charge de batterie restante, afin d'optimiser la consommation énergétique et de garantir que l'utilisateur atteigne sa destination sans panne de batterie.

Par **rétro-ingénierie du bus CAN** du vélo, nous avons pu lire le flux de données de différents capteurs présents d'origine sur le VAE. Les données d'intérêt sont traitées par un **module embarqué (ESP32)** qui communique en **Bluetooth Low Energy (BLE)** avec un smartphone. Une **application mobile iOS** a été développée pour faire le pont entre le VAE, l'utilisateur et une **base de données cloud (Turso)** à travers Internet. Nous avons validé l'**acquisition et la transmission en temps réel des données critiques** (batterie, couple, vitesse, puissance) vers une base de données en ligne.

<p align="center">
  <img src="docs/figures/velo.png" alt="Winora Sinus iX10" width="600"/>
  <br/>
  <em>Le Winora Sinus iX10, base de notre projet</em>
</p>

### Objectifs validés

1. **Étude et choix du mode d'acquisition** des données du vélo
2. **Réalisation d'un module de communication embarqué** pour relever les données en temps réel
3. **Traitement des données** pour les rendre exploitables
4. **Transmission sans fil** vers un smartphone puis vers une base de données distante

> **Note :** Les parties « algorithme d'IA » et « interface utilisateur avancée » n'ont pas été traitées dans le périmètre de ce prototype. Elles constituent les perspectives du projet.

---

## Matériel

| Composant | Description |
|-----------|-------------|
| **Vélo** | Winora Sinus iX10 |
| **Moteur** | Bosch Performance CX (250 W, 85 N·m) |
| **Batterie** | Bosch PowerTube 13,8 Ah (autonomie annoncée : 100 km) |
| **Microcontrôleur** | ESP32 Wroom 32 Dev-Kit (uPesy) |
| **Transceiver CAN** | SN65HVD230 (conversion de niveaux logiques) |
| **Connectique** | Connecteur/câble RJ45 (alimentation + CAN sur un seul câble, type PoE) |
| **Alimentation** | Convertisseur DC-DC (13,5 V → 5 V) |
| **Smartphone** | iPhone (application iOS en Swift) |
| **Cloud** | Turso Cloud (base de données libSQL/SQLite distante) |

---

## Architecture du système

Le système s'articule autour de trois blocs fonctionnels :

<p align="center">
  <img src="docs/figures/diag_conception.png" alt="Diagramme de conception" width="700"/>
  <br/>
  <em>Diagramme de conception préliminaire du projet</em>
</p>

```
┌─────────────┐     CAN      ┌──────────┐     BLE      ┌──────────────┐     HTTPS     ┌─────────────┐
│  VAE Bosch  │ ───────────► │  ESP32   │ ───────────► │  iPhone      │ ────────────► │ Turso Cloud │
│  (capteurs) │  500 kbps    │  module  │  caractéristiques│  (app iOS) │   libSQL      │  (SQLite)    │
└─────────────┘              └──────────┘               └──────────────┘               └─────────────┘
```

1. **Acquisition** : le module ESP32 se connecte au bus CAN du vélo via la prise de recharge de la batterie (qui expose les lignes CAN-H et CAN-L) et lit les trames à 500 kbps.
2. **Transmission locale** : l'ESP32 décode les trames d'intérêt et les transmet en BLE au smartphone.
3. **Stockage distant** : l'application iOS envoie les données structurées (avec géolocalisation GPS) à une base de données Turso Cloud via HTTPS.

---

## Rétro-ingénierie du bus CAN

Le VAE est doté d'un système d'assistance **Bosch** dont les composants communiquent via le **protocole CAN** (Controller Area Network), standard industriel originate du secteur automobile.

### Méthode

L'accès au bus CAN se fait depuis le **port de recharge de la batterie Bosch**, qui expose les signaux CAN-H et CAN-L :

<p align="center">
  <img src="docs/figures/pins_batterie_bosch.png" alt="Pinout batterie Bosch" width="400"/>
  <br/>
  <em>Brochage de la prise de recharge de la batterie Bosch</em>
</p>

Un **oscilloscope** a d'abord été utilisé pour visualiser l'activité du bus et identifier les identifiants de trames par tests successifs (tourner la roue, appliquer un couple au pédalier, activer le moteur, etc.). Des **scripts Python** (voir [`can_reverse_engineering/`](can_reverse_engineering/)) ont ensuite permis d'écouter le flux BLE en temps réel, de filtrer les identifiants et de corréler les valeurs hexadécimales avec les grandeurs physiques.

<p align="center">
  <img src="docs/figures/intercan.png" alt="Méthode d'analyse" width="600"/>
  <br/>
  <em>Méthode d'analyse des données CAN par rétro-ingénierie</em>
</p>

### Identifiants CAN identifiés

| Identifiant | Grandeur physique | Décodage |
|-------------|-------------------|----------|
| `0x03B` | Niveau d'assistance (Eco/Tour/Sport/Turbo) | `data[0]` |
| `0x0D1` | Vitesse de la roue arrière | `(data[0] << 8) \| data[1]` × 0,01 km/h |
| `0x0D2` | Vitesse de rotation du pédalier (cadence) | `(data[0] << 8) \| data[1]` tr/min |
| `0x111` | État de charge de la batterie (SoC) | `data[6]` (%) |
| `0x206` | Couple au pédalier | `(data[2] << 8) \| data[3]` × 0,1 N·m |
| `0x101` | Puissance électrique instantanée | `(data[4] << 8) \| data[5]` × 0,1 W |
| `0x202` | Autonomie estimée | `(data[4..7])` mètres |
| `0x170` | Température du moteur | `(data[0] << 8) \| data[1]` (K × 100) |

> Les données circulent **en clair** (non chiffrées) sur le bus CAN du constructeur. Les coefficients multiplicateurs ont été déterminés par corrélation avec la documentation communautaire (voir [Bibliographie](#bibliographie)).

---

## Module embarqué ESP32

### Schéma de principe

<p align="center">
  <img src="docs/figures/circuit.png" alt="Schéma du module" width="700"/>
  <br/>
  <em>Schéma de principe du module de communication</em>
</p>

Le module est construit autour de quatre composants :

- **Connecteur RJ45** : interface physique avec le vélo (alimentation + CAN-H + CAN-L sur paires torsadées, à la manière du PoE)
- **Convertisseur DC-DC** : abaisse la tension batterie (13,5 V) à 5 V pour alimenter l'ESP32
- **ESP32 Wroom 32** : microcontrôleur dual-core (un cœur pour le CAN, un pour le BLE)
- **Transceiver SN65HVD230** : adaptation des niveaux logiques entre le bus CAN (2,5–3,5 V) et l'ESP32 (0–3,3 V)

### Intégration sur le vélo

Le module est fixé sur le **porte-gourde** du tube diagonal du cadre, dans un boîtier imprimé en 3D :

<p align="center">
  <img src="docs/figures/module_branche.jpg" alt="Module connecté" width="400"/>
  <img src="docs/figures/module.jpg" alt="Détail du module" width="400"/>
  <br/>
  <em>Implantation du module de communication sur le vélo</em>
</p>

### Versions du logiciel embarqué

Trois versions du firmware ont été développées (voir [`ESP32/src/sourcecode/`](ESP32/src/sourcecode/)) :

| Version | Fichier | Description |
|---------|---------|-------------|
| **v1** | `ESP32CANv1.cpp` | Transmission du flux CAN **brut** en Bluetooth Classic, avec en-tête `0xAA` |
| **v1.1** | (itération de v1) | Migration vers **BLE** (compatible iPhone) — une seule caractéristique de 20 octets |
| **v2** | `ESP32CANv2.cpp` | **Décodage embarqué** : extraction des 8 grandeurs d'intérêt, moyenne glissante (5 échantillons), transmission via **8 caractéristiques BLE dédiées** |

### Architecture BLE (version 2)

<p align="center">
  <img src="docs/figures/ble_architecture_v2.png" alt="Architecture BLE v2" width="700"/>
  <br/>
  <em>Architecture BLE de la version 2 — une caractéristique par grandeur physique</em>
</p>

Chaque caractéristique BLE possède un **descripteur utilisateur explicite** (nom + unité), rendant les données auto-descriptives sans besoin de documentation externe :

| Caractéristique | UUID (extrait) | Unité |
|-----------------|----------------|-------|
| Assist Level | `a2f4b901...` | 1–4 (Eco→Turbo) |
| Wheel Speed | `d20f8a3d...` | 1/100 km/h |
| Pedal Speed | `f45797a6...` | tr/min |
| Pedal Torque | `cc0a2290...` | 1/10 N·m |
| Battery SOC | `b907868b...` | % |
| Instant Power | `e5c8a1b4...` | 1/10 W |
| Range | `d9b1c5e7...` | m |
| Motor Temp | `a1b2c3d4...` | 1/100 K |

<p align="center">
  <img src="docs/figures/ble_lightblue.png" alt="Connexion BLE Lightblue" width="300"/>
  <br/>
  <em>Visualisation des caractéristiques BLE avec l'application Lightblue</em>
</p>

### Dépendances

- [ESP32-TWAI-CAN](https://github.com/handmade0octopus/ESP32-TWAI-CAN/) — bibliothèque CAN pour ESP32 (handmade0octopus, mdxs, DM6JM)
- Bibliothèque BLE native de l'ESP32 Arduino core

---

## Application mobile iOS

L'application **MESI eBike** a été développée en **Swift** sous **Xcode**. Deux versions existent dans [`ios_app/`](ios_app/) :

> [!NOTE]
> Le code Swift de l'application a été produit en grande partie par **programmation assistée par IA** (« vibe coding »). Voir la note de transparence en tête de document.

### Version beta — `MESI eBike (beta)`

Preuve de concept : connexion BLE au module, réception et affichage des **trames CAN brutes** avec filtrage par identifiant. Outil pratique pendant la phase de rétro-ingénierie.

<p align="center">
  <img src="docs/figures/app_raw.png" alt="App beta" width="300"/>
  <br/>
  <em>Vue de l'acquisition CAN brute (version beta)</em>
</p>

### Version 1.0 — `MESI eBike (Data Acq.)`

Version aboutie adaptée à l'architecture BLE v2 :

- **Connexion BLE** aux 8 caractéristiques du module (`BLEManager.swift`)
- **Affichage en jauges** des métriques principales (couple, vitesse, batterie, puissance)
- **Enregistrement par sessions** numérotées (segmentation par trajet)
- **Géolocalisation GPS** (latitude, longitude, altitude, précision)
- **Envoi direct vers Turso Cloud** (`DataSender.swift`) sans API intermédiaire
- **Échantillonnage par distance** : envoi tous les *n* mètres paramétrables (1–50 m)

<p align="center">
  <img src="docs/figures/app_recording.png" alt="App enregistrement" width="300"/>
  <br/>
  <em>Application version 1.0 en cours d'enregistrement</em>
</p>

### Configuration requise

1. Copier `credentials.example.swift` sous le nom `credentials.swift`
2. Renseigner l'URL et le token de votre base Turso (voir [Stockage cloud Turso](#stockage-cloud-turso))
3. Compiler et déployer sur iPhone via Xcode

> **Sécurité :** le fichier `credentials.swift` est dans le `.gitignore` et ne doit **jamais** être commité.

---

## Stockage cloud Turso

Face aux limitations des offres gratuites de serveurs web (réinitialisation du disque après 15 min d'inactivité sur Render, perdues des données SQLite), nous avons migré vers **Turso Cloud** qui offre la **persistance des données** dans sa formule gratuite.

### Schéma de la table `data`

```sql
CREATE TABLE IF NOT EXISTS data (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    timestamp TEXT NOT NULL,
    latitude REAL,
    longitude REAL,
    horizontal_accuracy REAL,
    altitude REAL,
    assist_level INTEGER,
    wheel_speed INTEGER,
    pedal_speed INTEGER,
    pedal_torque INTEGER,
    soc INTEGER,
    instant_power INTEGER,
    range INTEGER,
    motor_temp INTEGER,
    record_session_counter INTEGER,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

L'application iOS utilise le **SDK Swift LibSQL** pour se connecter directement à la base distante en HTTPS — **aucun serveur web intermédiaire n'est nécessaire** pour la collecte de données.

### Création de votre propre base Turso

```bash
# Installer le CLI Turso
curl -sSfL https://get.tur.so/install.sh | bash

# Créer une base de données
turso db create mesi-ebike

# Obtenir l'URL
turso db show mesi-ebike --url

# Générer un token d'authentification
turso db tokens create mesi-ebike
```

---

## Analyse des résultats (MATLAB)

Le script [`matlab/analyse_resultats.m`](matlab/analyse_resultats.m) permet de visualiser les données collectées (fichier [`data/eBike.csv`](data/eBike.csv)) :

- **Altitude** du parcours (m)
- **Couple au pédalier** (1/10 N·m)
- **Puissance instantanée du moteur** (1/100 W) avec superposition du **niveau d'assistance**

<p align="center">
  <img src="docs/figures/resultats_parcours.png" alt="Résultats parcours" width="700"/>
  <br/>
  <em>Évolution de différents paramètres lors d'un parcours de 30 minutes</em>
</p>

### Utilisation

```matlab
% Dans MATLAB, placer eBike.csv dans le même dossier que le script
analyse_resultats
```

### Aperçu des données

Le fichier [`data/eBike.csv`](data/eBike.csv) contient un extrait réel de **973 points de mesure** collectés lors d'un parcours, avec les colonnes : `id`, `timestamp`, `latitude`, `longitude`, `horizontal_accuracy`, `altitude`, `assist_level`, `wheel_speed`, `pedal_speed`, `pedal_torque`, `soc`, `instant_power`, `range`, `motor_temp`, `created_at`.

---

## Structure du dépôt

```
MESI-eBike/
├── README.md                     # Ce fichier
├── LICENSE                       # Licence MIT
├── CITATION.cff                  # Métadonnées de citation
├── refs.bib                      # Bibliographie BibTeX (rapport S2)
├── .gitignore
│
├── ESP32/                        # Firmware du module embarqué
│   └── src/
│       ├── header.hpp            # Définitions (pins, UUIDs BLE, IDs CAN)
│       ├── lib/
│       │   ├── bosch-can-decoder/    # Décodage des trames CAN Bosch
│       │   └── ble-can-handler/      # Helpers BLE
│       └── sourcecode/
│           ├── ESP32CANv1.cpp    # v1 : flux brut Bluetooth Classic
│           └── ESP32CANv2.cpp    # v2 : décodage + 8 caractéristiques BLE
│
├── ios_app/                      # Applications iOS (Swift / Xcode)
│   ├── MESI eBike (beta)/        # Preuve de concept (trames brutes)
│   └── MESI eBike/               # Version 1.0 (Data Acq. + Turso)
│       └── MESI eBike (Data Acq.)/
│           ├── BLEManager.swift      # Connexion BLE
│           ├── LocationManager.swift # GPS + sessions
│           ├── DataSender.swift      # Envoi Turso Cloud
│           ├── ContentView.swift     # Interface utilisateur
│           └── credentials.example.swift
│
├── can_reverse_engineering/      # Scripts Python de rétro-ingénierie CAN
│   ├── CAN_monitor_BLEv2.py          # Moniteur BLE avec filtre d'IDs
│   ├── Affichage_CAN_Velo.py         # Affichage simple des trames
│   ├── AffichageCAN_CSV_Filtre.py    # Enregistrement CSV avec décodage
│   ├── Affichage_graphique_ID_filtre.py # Graphiques temps réel
│   ├── affichage_donnees_CAN_depuis_csv.py # Analyse de CSV
│   └── unique_id_list.txt            # Liste des IDs CAN découverts
│
├── matlab/                       # Analyse des résultats
│   └── analyse_resultats.m           # Visualisation MATLAB
│
├── data/                         # Données collectées
│   └── eBike.csv                     # Extrait de 973 points de mesure
│
└── docs/
    └── figures/                  # Figures du README et du rapport
```

---

## Installation et utilisation

### Prérequis

- **ESP32** : Arduino IDE ou PlatformIO avec le support ESP32, bibliothèque [ESP32-TWAI-CAN](https://github.com/handmade0octopus/ESP32-TWAI-CAN/)
- **iOS** : Xcode 15+, iPhone avec iOS 16+, compte développeur Apple (pour le BLE en arrière-plan)
- **Python** : 3.9+ avec `bleak`, `pandas`, `matplotlib` (pour les scripts de rétro-ingénierie)
- **MATLAB** : R2020+ (pour l'analyse des résultats)
- **Turso** : compte sur [turso.tech](https://turso.tech) (offre gratuite suffisante)

### Flasher l'ESP32

1. Installer la bibliothèque ESP32-TWAI-CAN via le gestionnaire de bibliothèques Arduino
2. Ouvrir `ESP32/src/sourcecode/ESP32CANv2.cpp`
3. Sélectionner la carte **ESP32 Wroom 32 Dev-Kit**
4. Compiler et flasher

### Compiler l'application iOS

1. Ouvrir `ios_app/MESI eBike/MESI eBike (Data Acq.).xcodeproj` dans Xcode
2. Copier `credentials.example.swift` → `credentials.swift` et renseigner vos identifiants Turso
3. Connecter un iPhone et lancer la compilation

### Utiliser les scripts Python de rétro-ingénierie

```bash
cd can_reverse_engineering
pip install bleak pandas matplotlib

# Écouter toutes les trames CAN en BLE
python CAN_monitor_BLEv2.py

# Filtrer sur des IDs spécifiques
python CAN_monitor_BLEv2.py --ids 0x0D1,0x206,0x111

# Enregistrer dans un CSV avec décodage
python AffichageCAN_CSV_Filtre.py --ids 0x101,0x0D3,0x0D4,0x048,0x206
```

---

## Perspectives

Les pistes d'amélioration et de poursuite du projet :

### Améliorations du module

- **Étanchéification** du boîtier (joints, connecteurs IP, presse-étoupe)
- **Intégration dans le cadre** du vélo (PCB dédié, microcontrôleur plus compact)

### Hébergement et IA

- **Constitution d'un jeu de données** : objectif minimal de **20 heures de trajets** variés (montée, descente, plat, différents modes d'assistance)
- **Échantillonnage « distance-series »** : collecte tous les *n* mètres plutôt que tous les *n* secondes, pour lier directement la consommation à la distance parcourue
- **Modèles d'IA envisagés** :
  - **XGBoost** pour la prédiction de consommation énergétique sur segments de route
  - **Apprentissage par renforcement** pour la recommandation dynamique du mode d'assistance

<p align="center">
  <img src="docs/figures/xgboost.png" alt="XGBoost" width="400"/>
  <br/>
  <em>Piste d'algorithme : XGBoost pour la prédiction de consommation</em>
</p>

- **Retour vers une architecture serveur** (FastAPI + base cloud dédiée) pour l'exécution du modèle d'IA et le renvoi des conseils à l'application

---

## Licence

Ce projet est distribué sous **licence MIT**. Voir le fichier [`LICENSE`](LICENSE) pour plus de détails.

En résumé : vous êtes libre d'utiliser, modifier, distribuer et vendre ce code, y compris dans des projets commerciaux, à condition de conserver la notice de copyright originale.

---

## Citation

Si vous utilisez ce projet dans vos travaux de recherche ou vos projets, merci de le citer comme suit :

### Format BibTeX

```bibtex
@misc{clave2026mesiebike,
  author       = {Clavé, Dylan and Roig, Ghislain},
  title        = {MESI eBike — VAE connecté : relevé de mesures et exploitation par IA},
  year         = {2026},
  howpublished = {\url{https://github.com/czerwone/MESI-eBike}},
  note         = {Projet de Master 1 MESI — Université de Strasbourg, Faculté de Physique et d'Ingénierie}
}
```

### Format texte

> Clavé, D., & Roig, G. (2026). *MESI eBike — VAE connecté : relevé de mesures et exploitation par IA* [Projet informatique]. Université de Strasbourg, Faculté de Physique et d'Ingénierie. https://github.com/czerwone/MESI-eBike

Un fichier [`CITATION.cff`](CITATION.cff) est également disponible à la racine du dépôt pour une citation facile via GitHub.

---

## Bibliographie

Les références complètes au format BibTeX sont disponibles dans [`refs.bib`](refs.bib). Principales sources utilisées pour ce projet :

### Rétro-ingénierie du bus CAN Bosch

- **bosch_nerds** — *Reverse Engineering BOSCH CAN BUS Protocol BOSCH Performance Line CX (Gen4)*. Projet open source. [git.cccfr.de/bosch-nerds/ebike](https://git.cccfr.de/bosch-nerds/ebike) (2022)
- **LOGRE** — *Bosch E-Bike Wiki*. Laboratoire Ouvert Grenoblois. [wiki.logre.eu/index.php/BOSCH_E-Bike](https://wiki.logre.eu/index.php/BOSCH_E-Bike)
- **Pedelec-Forum.de** — *Bosch Active CAN-Daten Sammlung*. [pedelecforum.de](https://www.pedelecforum.de/forum/index.php?threads/bosch-active-can-daten-sammlung.40358/) (2016)

### Intelligence artificielle et optimisation énergétique

- Burani, E., Cabri, G., & Leoncini, M. (2022). *An algorithm to predict e-bike power consumption based on planned routes*. **Electronics**, 11(7), 1105. [doi:10.3390/electronics11071105](https://doi.org/10.3390/electronics11071105)
- Niu, Z., Tang, Y., Li, J., Ai, Q., & He, X. (2025). *RoadPowerFM: Graphormer-Jepa-based foundation model for road-power coupling network*. **IEEE Transactions on Smart Grid**, 16(5), 4004–4014. [doi:10.1109/tsg.2025.3578842](https://doi.org/10.1109/tsg.2025.3578842)
- Zhu, Z., Gupta, S., Gupta, A., & Canova, M. (2021). *A Deep Reinforcement Learning Framework for Eco-driving in Connected and Automated Hybrid Electric Vehicles*. arXiv. [doi:10.48550/arXiv.2101.05372](https://doi.org/10.48550/arXiv.2101.05372)

### Outils et bibliothèques

- **handmade0octopus, mdxs, DM6JM** — *ESP32-TWAI-CAN*. Bibliothèque CAN pour ESP32. [github.com/handmade0octopus/ESP32-TWAI-CAN](https://github.com/handmade0octopus/ESP32-TWAI-CAN/) (2025)
- **OpenRouteService** — HeiGIT GmbH. [openrouteservice.org](https://openrouteservice.org/)

---

<p align="center">
  <sub>Projet réalisé au Hall Technologique d'Illkirch-Graffenstaden — Faculté de Physique & d'Ingénierie, 3-5 Rue de l'Université, 67000 Strasbourg</sub>
</p>
