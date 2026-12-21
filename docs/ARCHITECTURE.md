# Architecture de HamzaOS

HamzaOS est un système **Linux Live** (démarrage sur clé USB, aucune installation) conçu pour redonner une seconde vie à un portable (cible : **Celeron N4100, GPU Intel UHD 600**), **sans toucher au système interne (Windows 11 ou ChromeOS)**. L'image est reconstruite à chaque `git push` par GitHub Actions.

## 1. Fiche d'identité

| Élément | Choix |
|---|---|
| Nom | **HamzaOS** (version dans `VERSION`) |
| Base | **Debian 13 « trixie » (stable)** : noyau LTS 6.12, paquets maintenus, firmwares et microcode Intel dans `non-free-firmware` (pilote NVIDIA dans `non-free` pour le profil facultatif) |
| Outil de build | **live-build** (l'outil officiel des images Debian Live), exécuté dans un conteneur `debian:trixie` |
| Image | ISO **hybride** (isohybrid) : BIOS (syslinux) + UEFI (GRUB), compatible Rufus, balenaEtcher, Ventoy, `dd` |
| Bureau | **Xfce 4.20 sur X11** (léger, stable ; X11 est aussi requis par le profil nvidia) |
| Gestionnaire de connexion | LightDM, connexion automatique de l'utilisateur `hamza` (mot de passe `live`) |
| Réseau | NetworkManager + wpa_supplicant, économie d'énergie Wi-Fi désactivée |
| Audio | PipeWire (+ WirePlumber, compatibilité PulseAudio) |
| Mémoire | zram (zstd, taille virtuelle 100 % de la RAM, prévu pour 4 Go) + earlyoom |
| Navigateur | Firefox ESR (français) |
| Jeux | OpenJDK 21 + Prism Launcher installable en une commande (`hamza-install-minecraft`) |
| Langue / clavier / fuseau | `fr_FR.UTF-8`, clavier `fr` (AZERTY), `Africa/Casablanca`, horloge matérielle en heure locale comme Windows |

### Profil matériel de référence

Source : le relevé `mon_pc.txt` (`uname`, `lscpu`, `lspci`, `lsblk`). Il a été pris **dans le conteneur Linux d'un Chromebook** (hôte « penguin », périphériques virtio, disques `vda`/`vdb`) : le processeur est exact, mais le GPU, la RAM, le Wi-Fi et le stockage réels ne sont pas visibles. Ce qui est établi et ce qui est supposé :

| Composant | Relevé | Conséquence dans l'image |
|---|---|---|
| CPU | Intel Celeron N4100 (Gemini Lake, famille 6 modèle 122, 4 cœurs sans Hyper-Threading, 1,1 GHz, L2 4 Mio) | `intel-microcode` embarqué ; le relevé signale « Reg file data sampling : No microcode », le microcode est donc utile |
| GPU | Pas de GPU NVIDIA ni AMD ; l'iGPU du N4100 est l'**Intel UHD Graphics 600** (supposé d'après le CPU, `lspci` du conteneur ne le montre pas) | Pilote noyau `i915` + Mesa (`iris`/`anv`), firmware GuC/HuC. **Profil `intel` par défaut, sans NVIDIA** |
| RAM | Non visible (supposée 4 Go, configuration courante de ce processeur) | zram 100 % + earlyoom ; pas de `toram` ; Firefox ESR à surveiller |
| Stockage interne | Non visible (probablement eMMC) | Protégé en lecture seule par `hamza-ro-guard` (eMMC `mmcblk` inclus) |
| Wi-Fi | Non visible | Firmwares Intel, Realtek, Atheros, Broadcom, Marvell (`firmware-misc-nonfree`), MediaTek et TI en option |
| Audio | Non visible ; les Chromebooks Gemini Lake utilisent SOF + codec I2S | `firmware-sof-signed`, `alsa-ucm-conf` en option ; le son peut rester muet (voir checklist §3.6) |
| Firmware / Secure Boot | Non visible ; un Chromebook n'a pas de BIOS classique | Checklist §0-bis |

Pour obtenir la vraie fiche : sur un Chromebook, ouvrez `chrome://system` dans Chrome (sections meminfo, lspci, wifi_status…) ; sur un PC Windows, lancez `tools/windows/Collect-HardwareInfo.ps1` ; ou démarrez la clé et lancez `hamza-report`.

## 2. Compromis taille ISO / compatibilité

Cible : **2 à 3 Go**. Contrôlée par `scripts/check-iso.sh` (avertissement au-dessus de 3 Gio, **échec** si `filesystem.squashfs` dépasse 4 Gio, limite FAT32 du mode « ISO » de Rufus).

| Décision | Gain | Coût (estimation, à confirmer par le premier build) | Pourquoi |
|---|---|---|---|
| Firmwares Wi-Fi larges (`-iwlwifi`, `-realtek`, `-atheros`, `-brcm80211`, `-misc-nonfree`) sans les méta-paquets `firmware-linux*` | Wi-Fi fonctionne quelle que soit la carte du Chromebook | +150 à 250 Mo | Carte Wi-Fi inconnue. Les firmwares AMD et NVIDIA (inutiles ici) sont exclus : −100 Mo environ |
| Pas de NVIDIA, de DKMS ni d'en-têtes noyau (`linux-headers`) dans le profil `intel` | Image plus petite, plus rapide à construire, une cause d'échec en moins | −350 à −450 Mo par rapport au profil `nvidia` | Le N4100 n'a aucun GPU NVIDIA |
| Compression squashfs **xz** | −15 à −20 % vs zstd | Build plus long (+10 min), décompression un peu plus lente | La clé USB est le goulot : moins d'octets lus compense |
| `--apt-recommends false` | −500 Mo | Chaque dépendance utile est listée explicitement | Image maîtrisée |
| Pas de LibreOffice, pas de 32 bits, pas de Steam, pas d'installateur | −1 Go et plus | Pas de suite bureautique | Objectif : benchmark, Minecraft léger, navigation |
| Documentation, man pages, locales hors `en*`/`fr*` supprimées | −150 Mo | `man` indisponible | Hook `0900-hamza-finalize` |

Le profil `nvidia` (`HAMZA_GPU=nvidia`, dossier `profiles/nvidia/`) réajoute ces éléments pour un autre portable Optimus. Le **pilote NVIDIA de la branche Debian** gère Maxwell (GTX 950M) à Ada ; une carte très récente peut exiger une branche plus neuve.

## 3. Graphique : Intel UHD 600 (profil `intel`) et profil `nvidia` facultatif

**Profil `intel` (défaut, votre machine)** : l'iGPU Intel fait tout l'affichage et le rendu, sous X11, avec le pilote `modesetting` d'X.Org, le noyau `i915` et Mesa (OpenGL `iris`, Vulkan `anv`). Aucun pilote propriétaire, aucune compilation DKMS, donc rien qui dépende de Secure Boot.

- Le GPU de ce processeur est modeste (environ 12 unités d'exécution, mémoire partagée avec la RAM) : la RAM libre et la température limitent les FPS plus que le pilote.
- **Entrée de secours « failsafe »** : `nomodeset`, pilotes X génériques `fbdev`/`vesa`. C'est la parade à l'écran noir.
- Accélération vidéo : `intel-media-va-driver` (optionnel) pour la lecture H.264/H.265 matérielle dans Firefox.
- Paramètres à essayer **seulement en cas de gel ou d'écran qui clignote** (non activés par défaut, non validés ici) : `i915.enable_psr=0`, `i915.enable_dc=0`, `intel_idle.max_cstate=2`. À ajouter à la ligne du noyau (touche `e` dans le menu GRUB, ou `Tab` dans syslinux), un seul à la fois.

**Profil `nvidia`** (`HAMZA_GPU=nvidia`, fichiers dans `profiles/nvidia/config/`, copiés dans `config/` au build) : modèle Optimus sous **X11**, l'écran interne reste relié à l'iGPU, NVIDIA ne fait que calculer.

```
 Application ── prime-run ──► GPU NVIDIA (rendu OpenGL / Vulkan)
      │                              │ image copiée
      ▼                              ▼
 Application normale ──► iGPU (Mesa, pilote « modesetting ») ──► écran interne
```

- `0200-hamza-nvidia.hook.chroot` compile le module DKMS **pendant le build**, **fait échouer le build** s'il manque, puis génère `/etc/X11/xorg.conf.d/20-hamza-prime-offload.conf`.
- `nvidia-drm.modeset=1` (ligne de commande noyau dans `auto/config` et `modprobe.d/hamza-nvidia.conf`) ; `nouveau` mis sur liste noire.
- `prime-run <commande>` exporte `__NV_PRIME_RENDER_OFFLOAD=1`, `__GLX_VENDOR_LIBRARY_NAME=nvidia`, `__VK_LAYER_NV_optimus=NVIDIA_only`.
- Le module DKMS n'est pas signé : désactiver Secure Boot pour l'utiliser.

## 4. Réseau et énergie

- Firmwares : voir §2. Le test `hamza-selftest` lit `dmesg` à la recherche de `Direct firmware load ... failed`.
- `/etc/NetworkManager/conf.d/20-hamza.conf` : `wifi.powersave=2` (désactivé), adresse MAC aléatoire de scan désactivée (certaines cartes Broadcom/Realtek échouent).
- `/etc/modprobe.d/hamza-wifi.conf` : domaine réglementaire `MA` (Maroc), économie d'énergie Intel `iwlwifi` coupée.
- Énergie : `xfce4-power-manager` + `upower` + `polkitd` + `libpam-systemd` + `dbus-user-session`, c'est-à-dire tout ce qui évite l'erreur « Unable to connect to power manager » au boot. Pas de TLP (il met en veille les ports USB, donc la clé qui porte le système). Veille à la fermeture du capot **désactivée** : reprendre depuis une clé USB après suspension est peu fiable.

## 5. Protection de Windows

Trois niveaux, du plus au moins fort :

1. **Aucun installateur** dans l'image : impossible d'écraser le SSD par une manipulation malheureuse.
2. **Garde-fou noyau** (`90-hamza-windows-guard.rules` + `hamza-ro-guard`) : tout disque interne, SSD ou eMMC (ni USB, ni support live, ni virtuel) ; **une carte SD dans le lecteur du Chromebook est aussi traitée comme interne** et passe en lecture seule, sauf si elle porte la session live passe en lecture seule via `blockdev --setro`. Une écriture échoue avec « Operation not permitted » même en `root`. Désactivable : `hamza.windows=rw` ou `sudo hamza-windows-disk rw` (confirmation « OUI »).
3. **Aucun montage automatique** des volumes internes : ils n'apparaissent dans Thunar qu'à la demande, et se montent alors en lecture seule. Un volume Windows en démarrage rapide ou chiffré par BitLocker ne se monte de toute façon pas proprement.

`hamza-selftest` vérifie que chaque disque interne est bien en lecture seule.

## 6. Démarrage : BIOS, UEFI, Secure Boot

| Mode | Support | Remarque |
|---|---|---|
| UEFI (GPT ou MBR) | `/EFI/boot/bootx64.efi`, partition EFI intégrée à l'ISO hybride | Mode recommandé sur un PC Windows 11 ; sur un Chromebook avec firmware UEFI complet (MrChromebox) |
| Legacy du Chromebook (SeaBIOS, Ctrl+L) | syslinux (`isolinux.bin`) | Le firmware d'origine n'accepte qu'un chargeur « legacy » : voir la checklist §0-bis |
| BIOS / Legacy (CSM) | syslinux (`isolinux.bin`) | Windows 11 sur le SSD est en UEFI : démarrer la clé en Legacy n'a pas d'incidence sur lui |
| Secure Boot | `shim-signed` + `grub-efi-amd64-signed` embarqués ; `--uefi-secure-boot auto` activé si live-build le supporte | Profil `intel` : aucun module hors arbre, donc pas de blocage par Secure Boot liée au pilote. Profil `nvidia` : le module DKMS n'est pas signé, désactivez Secure Boot. Le Secure Boot de l'image elle-même est « au mieux » : non vérifié dans l'environnement de développement. Un Chromebook n'a pas de Secure Boot au sens PC |

## 7. Anatomie du dépôt et du build

```
auto/config ── lb config ──► config/ (listes de paquets, hooks, includes)
                                │
scripts/ci-build.sh (conteneur debian:trixie, privilégié)
   ├─ installe live-build et les outils d'image
   ├─ verify-packages.sh        : tous les paquets obligatoires existent ?
   ├─ resolve-optional-packages.sh : retient les paquets facultatifs présents
   ├─ lb config && lb build     : debootstrap → chroot → paquets → hooks → squashfs → ISO hybride
   └─ check-iso.sh              : structure de boot, taille, pilote i915 et firmwares, outils (modules NVIDIA si profil nvidia)
GitHub Actions : lint → build → artefact ISO → test QEMU (noyau + session + auto-test) → captures UEFI/BIOS
```

Ordre d'exécution dans le chroot : paquets (`config/package-lists/*.list.chroot`) → copie de `includes.chroot_after_packages/` → hooks `config/hooks/live/*.hook.chroot` par ordre alphabétique :

| Hook | Rôle |
|---|---|
| `0100-hamza-system` | locales, identité de l'OS, services (NetworkManager, zram, LightDM), paquets APT automatiques désactivés |
| `0200-hamza-nvidia` (profil nvidia seulement) | compilation DKMS vérifiée, configuration X PRIME offload |
| `0300-hamza-desktop` | fond d'écran SVG → PNG, thèmes avec repli, fond par écran xfdesktop |
| `0900-hamza-finalize` | `chmod`, `update-initramfs`, allègement de l'image |

## 8. Limites connues (honnêteté des mesures)

- **Clé USB vs SSD** : le système est lu depuis la clé (squashfs). Le démarrage, l'ouverture des applications et les premières charges sont plus lents que sur SSD, surtout en USB 2.0. Une fois en cache RAM, les FPS ne dépendent plus de la clé. L'option `toram` copie tout en RAM (≈ 4 Go libres nécessaires) : **inutilisable avec 4 Go de RAM**, elle n'est possible qu'avec 8 Go ou plus.
- **Écritures en RAM** : la session live écrit dans un overlay en mémoire. Prism Launcher + Minecraft + shaders = 2 à 3 Go de RAM consommés par les fichiers. Avec 4 Go de RAM c'est serré : fermer Firefox pendant les tests, garder zram actif, ou utiliser un disque de données USB pour les mondes Minecraft.
- **Mode fenêtré vs plein écran** : sous X11 avec compositeur, une fenêtre OpenGL passe par la composition (copie PRIME + composition) ; le plein écran non redirigé et le compositeur coupé (`hamza-bench-prep on`) s'en rapprochent. Comparez toujours plein écran contre plein écran. Minecraft Java en « plein écran » sous Linux est un plein écran XRandR/GLFW : légère différence avec Windows possible.
- **Pilotes et API différents** : Mesa/i915 sous Linux contre le pilote Intel Windows (versions, optimisations OpenGL ; OpenGL des deux côtés pour Heaven afin d'être comparable). Heaven 4.0 exige OpenGL 3.2 : l'UHD 600 le fournit sous Mesa.
- **Thermique** : la clé USB ne change rien, mais l'état initial du PC (température, poussière, mode ventilateur du firmware) oui. Voir le protocole.
- **Secure Boot / DKMS** : voir §6.
- **Pas de Wi-Fi, de son ni de GPU testables en machine virtuelle** : ils ne se valident que sur le vrai PC. Le conteneur Linux du Chromebook ne convient pas non plus pour construire ou tester l'ISO (10 Go de disque, pas de GPU).
