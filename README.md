# HamzaOS

Linux Live sur mesure (**Debian 13 « trixie » + Xfce**, profil **Intel Celeron N4100 / UHD 600**, profil NVIDIA PRIME en option), bootable sur clé USB, **sans toucher au système interne (Windows 11 ou ChromeOS)**. L'ISO est construite par GitHub Actions, testée automatiquement dans QEMU, puis testée par vous dans VirtualBox et sur le vrai PC.

> **Machine ciblée (relevé `mon_pc.txt`)** : Intel Celeron N4100 (Gemini Lake, 4 cœurs, 1,1 GHz), GPU Intel UHD 600 intégré, **aucun GPU NVIDIA**. Le relevé vient du conteneur Linux d'un **Chromebook** : la RAM, le Wi-Fi, le stockage réel et le firmware n'y figurent pas. L'image garde donc des firmwares Wi-Fi larges. Si votre PC est un Chromebook, lisez d'abord `docs/CHECKLIST_ANTI_BUGS.md` §0-bis : le firmware d'origine ne démarre pas une ISO Linux sans réglage.
> Le profil `nvidia` (pilote propriétaire, PRIME offload) reste disponible dans `profiles/nvidia/` pour un autre portable.

## Plan du dépôt

```text
hamzaos/
├── README.md · LICENSE · VERSION · Makefile
├── .github/
│   ├── workflows/build-iso.yml        lint → build ISO → artefact → test QEMU → release (tags v*)
│   ├── workflows/lint.yml             shellcheck, yamllint, XML, actionlint
│   └── ISSUE_TEMPLATE/                formulaire « Boucle de correction »
├── auto/config · build · clean        configuration live-build (noyau, boot, identité de session)
├── config/
│   ├── package-lists/*.list.chroot    paquets obligatoires (base, bureau, réseau, firmwares/GPU, outils, jeux)
│   ├── hooks/live/*.hook.chroot       système, bureau/thème, finalisation
├── profiles/nvidia/config/            profil facultatif (HAMZA_GPU=nvidia) : pilote NVIDIA DKMS, PRIME, modprobe
│   ├── includes.binary/LISEZMOI.txt   lisible depuis Windows à la racine de la clé
│   └── includes.chroot_after_packages/  fichiers copiés dans l'OS
│       ├── etc/                       NetworkManager, modprobe, sysctl, udev (garde Windows), LightDM, Xfce (skel)
│       └── usr/                       outils hamza-*, fond d'écran, lanceurs du bureau
├── packages/optional.txt              paquets facultatifs (retenus seulement s'ils existent dans trixie)
├── scripts/                           ci-build, verify-packages, check-iso, test-qemu, lint, build-docker
├── tools/windows/                     Collect-HardwareInfo, New-VirtualBoxVM, Verify-Iso, Prepare-WindowsBenchmark (PowerShell)
├── docs/                              ARCHITECTURE · CHECKLIST_ANTI_BUGS · BENCHMARK · BOUCLE_DE_CORRECTION
└── bench/results-template.md          tableau de résultats Windows vs Linux
```

## Démarrage rapide

### Actions manuelles (une seule fois, dans cet ordre)

1. **GitHub** : créez un dépôt **public** vide nommé `hamzaos` (les artefacts de 2,5 Go dépassent le quota gratuit des dépôts privés).
2. **Terminal** (Git installé), depuis le dossier du dépôt :
   ```bash
   git init -b main
   git add .
   git commit -m "HamzaOS 1.0.0"
   git remote add origin https://github.com/<votre-compte>/hamzaos.git
   git push -u origin main
   ```
3. **GitHub → onglet Actions** : activez les workflows si GitHub le demande, puis ouvrez *Build HamzaOS ISO* → **Run workflow**. Premier build : 40 à 70 minutes. Le profil par défaut est `intel` ; le champ *gpu_profile* de *Run workflow* permet de choisir `nvidia`.
4. **Télécharger l'ISO** : exécution terminée → section *Artifacts* → `hamzaos-iso-N` (connexion GitHub requise). Ou : `gh run download --name hamzaos-iso-N`.
5. **Démarrage du PC** : sur un PC Windows, menu de démarrage ponctuel (F12, F9, Échap), sinon désactiver *Fast Boot* (**sauvegardez d'abord la clé BitLocker**). Sur un **Chromebook**, il faut d'abord le mode développeur et le démarrage « legacy » (Ctrl+L), ou un firmware UEFI : voir la checklist §0-bis. Le mode développeur **efface les données ChromeOS locales**.

Aucun secret GitHub n'est nécessaire : le workflow n'utilise que le jeton fourni automatiquement.

### Ensuite

| Étape | Document |
|---|---|
| Vérifier build, VM, Wi-Fi, GPU, énergie ; flasher avec Rufus | [docs/CHECKLIST_ANTI_BUGS.md](docs/CHECKLIST_ANTI_BUGS.md) |
| Comprendre les choix (base, noyau, profil GPU, taille) | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) |
| Comparer Windows 11 et la clé USB | [docs/BENCHMARK.md](docs/BENCHMARK.md) |
| Un test échoue : quoi me renvoyer | [docs/BOUCLE_DE_CORRECTION.md](docs/BOUCLE_DE_CORRECTION.md) |

## Dans l'OS

Session live : utilisateur **hamza**, mot de passe **live** (connexion automatique, `sudo` sans mot de passe).

| Commande | Rôle |
|---|---|
| `hamza-selftest` | auto-test : démarrage, protection du disque interne, Wi-Fi, GPU, énergie, audio, outils |
| `hamza-gpu status` | état du GPU Intel (et NVIDIA si profil nvidia), rendu OpenGL |
| `prime-run <cmd>` | profil nvidia uniquement : exécute une commande sur le GPU NVIDIA |
| `hamza-bench-prep on` / `off` / `info` | prépare, restaure, décrit les conditions de benchmark |
| `hamza-monitor` | journal CSV températures / fréquences / charge CPU-GPU, avec résumé |
| `hamza-fps-stats a.csv b.csv` | FPS min / moy / max / 1 % low depuis MangoHud ou PresentMon |
| `hamza-install-minecraft` | installe Prism Launcher ; `… mangohud` pour le journal FPS |
| `hamza-report` | rapport structuré pour la boucle de correction |
| `hamza-windows-disk status` | état de la protection en lecture seule des disques internes |

## Développement

```bash
make lint        # shellcheck, yamllint, XML, Python, fins de ligne
make iso         # build local dans Docker (Linux / WSL2), ~25 Go libres
make test-qemu   # démarrage QEMU de la dernière ISO (noyau + auto-test, puis captures UEFI/BIOS)
```

Variables : `HAMZA_MIRROR`, `HAMZA_SECURITY_MIRROR` (miroirs Debian), `HAMZA_BUILD_ID`, `HAMZA_GPU` (`intel` par défaut, ou `nvidia`).

## Garanties et limites

- **Le disque interne n'est jamais écrit** (Windows comme ChromeOS) : pas d'installateur, disques internes (SSD, eMMC) en lecture seule au niveau noyau (`hamza.windows=rw` pour lever la garde, déconseillé).
- **Secure Boot** : la chaîne shim/grub signée est embarquée « au mieux » ; avec le profil nvidia, le module DKMS n'est pas signé. Le profil intel n'a pas ce problème.
- **Pas d'installation sur le SSD** : choix volontaire (objectif : tester sans risque). La persistance est possible via une partition `persistence`.
- **Performances** : un Celeron N4100 (UHD 600, 4 Go de RAM probables) fait tourner Minecraft vanilla à faible distance d'affichage ; les shaders resteront très lents, sous Windows comme sous Linux. Le benchmark mesure donc l'écart relatif, pas un confort de jeu.
- Limites des mesures (USB vs SSD, RAM, plein écran) : [docs/BENCHMARK.md §7](docs/BENCHMARK.md).

Licence : MIT (scripts et configuration). Les paquets Debian embarqués gardent leurs licences.
