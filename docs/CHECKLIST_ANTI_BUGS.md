# Checklist anti-bugs (avant de flasher la clé)

Faites les étapes dans l'ordre. Chaque case cochée élimine une famille de pannes. Les commandes `hamza-*` s'exécutent dans HamzaOS (terminal Xfce).

## 0. Préparation côté Windows (5 minutes, aucune modification du système)

- [ ] **Fiche matérielle** : `powershell -ExecutionPolicy Bypass -File tools\windows\Collect-HardwareInfo.ps1` (en administrateur). Gardez `fiche-materielle-hamzaos.md`.
- [ ] **BitLocker** : le script indique l'état. S'il est actif, **sauvegardez la clé de récupération** (<https://aka.ms/myrecoverykey>) : modifier Secure Boot dans le BIOS peut déclencher la demande de cette clé au prochain démarrage de Windows.
  Pour éviter toute demande : démarrez la clé avec le **menu de démarrage ponctuel** (F12, F9, Échap, Option selon la marque) sans toucher aux réglages BIOS ; sinon suspendez la protection avant : `manage-bde -protectors -disable C:` (réactivation : `manage-bde -protectors -enable C:`).
- [ ] **Démarrage rapide** de Windows : à désactiver si vous comptez lire des fichiers Windows depuis Linux (`powercfg /h off`, ou Options d'alimentation → « Choisir l'action des boutons d'alimentation »). Inutile pour le simple benchmark.
- [ ] Un **second PC ou téléphone** sous la main pour lire la documentation et copier les rapports.

## 0-bis. Si la machine est un Chromebook (à lire avant de flasher)

Le relevé reçu vient du conteneur Linux d'un Chromebook. Un Chromebook n'a pas de BIOS PC : son firmware d'origine ne démarre que ChromeOS, sauf réglage. Deux voies, de la moins à la plus intrusive :

- [ ] **Voie 1 : mode développeur + démarrage legacy (Ctrl+L)**. Le mode développeur **efface les données locales** de ChromeOS (sauvegardez d'abord) et affiche un écran d'avertissement à chaque démarrage. Dans un terminal ChromeOS (en mode développeur : Ctrl+Alt+Flèche-droite de la rangée du haut, ou `crosh` puis `shell`) : `sudo crossystem dev_boot_usb=1 dev_boot_legacy=1`, redémarrer, insérer la clé, **Ctrl+L**. Ctrl+U ne convient pas : il ne démarre que des images au format ChromeOS. Source : [documentation MrChromebox](https://docs.mrchromebox.tech/docs/getting-started) et [Arch Wiki](https://wiki.archlinux.org/title/Chromebook).
- [ ] Si Ctrl+L ne mène qu'à un bip ou démarre ChromeOS, votre modèle n'a pas de chargeur legacy utilisable : il faut installer le firmware « RW_LEGACY » (script MrChromebox, mode développeur requis), ou le firmware UEFI complet (nécessite de lever la protection en écriture du firmware, modification risquée : un mauvais flash peut rendre l'appareil inutilisable). Je ne l'ai pas automatisé : décidez-le en connaissance de cause.
- [ ] Flasher la clé en **mode DD** (Rufus : « Image DD » ; Etcher : par défaut), pas en mode ISO.
- [ ] **Windows 11 sur un Chromebook** : n'existe que si vous avez installé un firmware UEFI complet. Sinon il n'y a pas de Windows à préserver : la garde en lecture seule protège alors **ChromeOS** (eMMC `mmcblk`).
- [ ] Demandez à la machine ce qu'elle est : dans Chrome, `chrome://system` (sections meminfo, lspci, wifi_status) donne RAM, GPU et Wi-Fi réels. Envoyez-les : je ferai la dernière adaptation (firmware Wi-Fi, audio).

## 1. Vérification du build GitHub

- [ ] L'exécution *Build HamzaOS ISO* est verte (onglet **Actions**).
- [ ] Le résumé de l'exécution montre « Contrôle de l'ISO » sans ❌ : noyau, initramfs, `bootx64.efi`, isolinux, pilote i915 et firmware GPU Intel, firmwares Wi-Fi, outils HamzaOS (module NVIDIA seulement si profil nvidia).
- [ ] Le test **QEMU kernel** est vert (`HAMZA-CI-RESULT: PASS` dans l'artefact `hamzaos-qemu-*`, fichier `serial-kernel.log`).
- [ ] Taille de l'ISO ≤ 3 Go (sinon avertissement, non bloquant ; au-delà de 4 Gio pour le squashfs : bloquant).
- [ ] **Empreinte** : `tools\windows\Verify-Iso.ps1 -IsoPath .\hamzaos-....iso -ChecksumFile .\SHA256SUMS` affiche « OK ».

## 2. Test en machine virtuelle (VirtualBox)

Création automatique : `tools\windows\New-VirtualBoxVM.ps1 -IsoPath .\hamzaos-....iso` (ajoutez `-Firmware bios` pour la deuxième passe). Réglages équivalents à la main :

| Réglage VirtualBox | Valeur |
|---|---|
| Type / version | Linux / Debian (64-bit) |
| Mémoire | **6144 Mo** (4096 à 8192 acceptés ; en dessous de 3 Go, `toram` et Firefox échouent) |
| Processeurs | **4** |
| Carte graphique | contrôleur **VMSVGA**, mémoire vidéo **128 Mo**, **accélération 3D activée** |
| Système → Carte mère | **Activer EFI** pour la passe UEFI ; décocher pour la passe BIOS |
| Stockage | lecteur optique avec l'ISO ; **aucun disque dur nécessaire** |
| Réseau | NAT |
| Ordre de démarrage | Optique en premier |

À constater, dans les deux modes (EFI puis BIOS) :

- [ ] Le menu de démarrage HamzaOS s'affiche, puis le bureau Xfce avec le fond d'écran bleu-vert, **sans écran noir** (≈ 1 à 2 minutes).
- [ ] Panneau du haut : menu, tâches, texte `CPU … % …°C · RAM …`, graphe CPU, volume, énergie, horloge.
- [ ] `hamza-selftest` : **aucun `[FAIL]`**. Les `[WARN]` « pas de Wi-Fi » et « UPower sans périphérique » sont normaux en VM ; « pas de GPU NVIDIA » est **normal sur ce PC** (Intel seul).
- [ ] Aucune boîte de dialogue d'erreur Power Manager à l'ouverture de session.
- [ ] Si l'écran reste noir : réglage **VBoxSVGA** sans 3D, ou entrée **failsafe** du menu. Notez lequel fonctionne dans votre rapport.

Alternative sans VirtualBox : `bash scripts/test-qemu.sh hamzaos-....iso all` (Linux/WSL ; produit des captures dans `out/qemu/`).

## 3. Contrôles sur le vrai PC (clé branchée, avant tout benchmark)

Lancez **`hamza-selftest`** (icône « HamzaOS - Auto-test » sur le bureau). Chaque point ci-dessous correspond à un bloc du test.

### 3.1 Wi-Fi et réseau

- [ ] `nmcli device` : une ligne `wifi` en état `connecté` ou `déconnecté` (pas absente).
- [ ] Icône réseau du panneau : liste des réseaux visibles ; connexion à votre box.
- [ ] `rfkill list` : aucun `Hard blocked: yes` (sinon touche Fn/interrupteur radio).
- [ ] `sudo dmesg | grep -iE "firmware.*(failed|not found)"` : **aucune ligne**. Sinon, relevez le nom du fichier manquant et envoyez `hamza-report`.
- [ ] `lspci -nnk | grep -A3 -i network` : « Kernel driver in use: » non vide (iwlwifi, rtw88, ath10k_pci, brcmfmac…).
- [ ] `ping -c3 1.1.1.1` répond.

### 3.2 GPU Intel UHD 600

```bash
lspci -nnk | grep -A3 -E "VGA|Display"   # un GPU Intel, « Kernel driver in use: i915 »
glxinfo -B | grep -E "OpenGL (renderer|version)"   # « Mesa Intel(R) UHD Graphics 600 (GLK 2) » ou voisin
vulkaninfo --summary | grep deviceName   # facultatif : Vulkan (anv)
vainfo                                   # facultatif : décodage vidéo matériel
sudo dmesg | grep -iE "i915|guc|huc|dmc" # chargement des firmwares GPU, sans « failed »
hamza-gpu status                         # synthèse
```

- [ ] `i915` est le pilote en usage ; le rendu OpenGL cite Mesa Intel (pas « llvmpipe » : ce serait un rendu logiciel, donc le pilote a échoué).
- [ ] Aucune ligne `firmware ... failed` pour `i915/glk_*`.
- [ ] `glmark2` (ou Heaven en Low) tourne en plein écran sans plantage ni écran noir (sinon entrée failsafe).
- [ ] Gel de l'écran ou clignotements après quelques minutes : essayer, un par un, `i915.enable_psr=0`, `i915.enable_dc=0`, `intel_idle.max_cstate=2` (non validés ici), puis envoyer `hamza-report`.
- [ ] *Profil nvidia uniquement* : `nvidia-smi` répond, `prime-run glxinfo -B` cite NVIDIA, rendu par défaut = iGPU.

### 3.2-bis Audio, clavier et pavé tactile (Chromebook)

- [ ] `aplay -l` et `wpctl status` : une carte autre que « Dummy Output » ; `pactl list short sinks`.
- [ ] Pas de son : sur les Chromebooks Gemini Lake, l'audio (SOF + codec I2S) est le point le plus fragile sous Linux. HamzaOS embarque `firmware-sof-signed` et `alsa-ucm-conf` (si présents dans trixie), ce qui ne suffit pas toujours ; le projet [chromebook-linux-audio](https://github.com/WeirdTreeThing/chromebook-linux-audio) existe pour ces cas. Faites `hamza-report --step "Audio"` et envoyez le rapport, avec `dmesg | grep -iE "sof|snd"`.
- [ ] Clavier : un Chromebook n'a ni Suppr ni (selon le modèle) de vraies touches F1-F12 ; vérifiez la rangée du haut et la touche Recherche, et notez ce qui ne répond pas dans le rapport. Pavé tactile : tapotement activé par défaut.

### 3.3 Énergie et écrans

- [ ] `journalctl -b -p 3 --no-pager` : pas d'erreur `xfce4-power-manager`, `upower`, `logind`.
- [ ] `pgrep -a xfce4-power-manager` : processus présent. L'icône batterie du panneau affiche le niveau.
- [ ] Luminosité : touches Fn ou curseur de l'icône batterie ; `ls /sys/class/backlight/` non vide.
- [ ] Fermer le capot : **rien ne se passe** (suspension volontairement désactivée). Menu Actions → Veille manuelle déconseillée sur clé USB.
- [ ] Résolution native détectée : `xrandr --current | grep '\*'`.

### 3.4 Disques et Windows

- [ ] `lsblk -o NAME,SIZE,RO,TRAN,MODEL` : le SSD interne est en **RO=1** ; la clé (TRAN=usb) n'est pas concernée.
- [ ] `hamza-windows-disk status` confirme. Ne **jamais** utiliser `hamza-windows-disk rw` pendant ces tests.

### 3.5 Premier boot : si ça ne passe pas

| Symptôme | Cause probable | Action |
|---|---|---|
| La clé n'apparaît pas dans le menu de démarrage | Secure Boot ou « Fast Boot » du BIOS | Menu F12 → entrée « UEFI: <marque de la clé> » ; sinon désactiver Secure Boot (clé BitLocker sauvegardée !) |
| « Verification failed: (0x1A) Security Violation » | Secure Boot refuse le chargeur | Désactiver Secure Boot, ou reflasher en mode DD |
| Écran noir après le menu | Pilote graphique / KMS (`i915`) | Redémarrer, choisir **failsafe** ; puis `hamza-report --step "Boot clé USB réel"` |
| Écran noir seulement en plein écran 3D | Compositeur / Mesa | `hamza-bench-prep on` (coupe le compositeur) ; vérifier `glxinfo -B` (profil nvidia : `prime-run glxinfo -B`) |
| *(profil nvidia)* `nvidia-smi` : « couldn't communicate with the NVIDIA driver » | Module non chargé (Secure Boot, ou carte trop récente pour le pilote) | `dmesg \| grep -i nvidia` ; désactiver Secure Boot ; envoyer le rapport |
| Pas de Wi-Fi | Firmware absent ou carte inconnue | `lspci -nnk`, `dmesg \| grep -i firmware`, envoyer le rapport (identifiants PCI) |
| Wi-Fi lent / coupures | Économie d'énergie, domaine réglementaire | `iw reg get` (doit être `MA` ou votre pays) ; `iwconfig`/`iw dev wlan0 get power_save` = off |
| Souris/clavier gelés | USB autosuspend | Ajouter `usbcore.autosuspend=-1` au démarrage |
| Système très lent | Clé USB 2.0 ou RAM saturée | Fermer Firefox pendant les tests ; `toram` impossible avec 4 Go de RAM (≥ 8 Go requis) |

## 4. Flasher la clé USB

La clé doit faire **8 Go minimum** ; **tout son contenu sera effacé**. Windows et le SSD interne ne sont pas touchés : Rufus ne propose que les périphériques amovibles.

### 4.1 Rufus (recommandé), mode Image DD

Rufus ≥ 4.x, lancé en administrateur : <https://rufus.ie>.

1. Branchez la clé. Dans **Périphérique**, sélectionnez la clé (vérifiez nom et capacité). Ne cochez **pas** « Lister les disques durs USB » dans les propriétés avancées : cela évite d'afficher d'autres disques.
2. **SÉLECTION** → choisissez `hamzaos-….iso`. Rufus détecte une image **ISOHybrid**.
3. Cliquez **DÉMARRER**. La fenêtre « Image ISOHybrid détectée » apparaît : choisissez **« Écrire en mode Image DD »** → OK.
4. Acceptez l'avertissement d'effacement de la clé. Attendez **PRÊT** (3 à 8 minutes selon la clé).
5. Cliquez **FERMER**, puis éjectez la clé proprement (« Retirer le périphérique en toute sécurité »).

Le mode DD écrit l'image telle quelle : table de partitions hybride avec partition EFI, démarrage **UEFI et BIOS**. Rufus affiche alors le schéma « MBR » ; c'est normal, les champs sont grisés.

### 4.2 Rufus en mode ISO (si le mode DD ne démarre pas, ou pour la persistance)

Dans la fenêtre « ISOHybrid détectée », choisissez **« Écrire en mode Image ISO »**, puis :

| Champ | UEFI | Legacy BIOS |
|---|---|---|
| Schéma de partition | **GPT** | **MBR** |
| Système cible | **UEFI (non CSM)** | **BIOS (ou UEFI-CSM)** |
| Système de fichiers | **FAT32** (le squashfs fait moins de 4 Gio) | FAT32 |
| Taille de cluster | par défaut | par défaut |
| Partition persistante | curseur facultatif (ex. 4 Go) | idem |

Si Rufus propose de télécharger des fichiers Syslinux, acceptez. Pour la persistance, vérifiez après flash qu'une partition ext4 d'étiquette `persistence` contient un fichier `persistence.conf` avec la ligne `/ union` (sinon créez-le), puis démarrez avec `persistence` (voir `LISEZMOI.txt` sur la clé).

### 4.3 Équivalents

- **balenaEtcher** : *Flash from file* → ISO → *Select target* (clé) → *Flash!*. Même résultat que le mode DD.
- **Ventoy** : copiez l'ISO sur la clé Ventoy ; au menu choisir l'ISO, mode *Normal* (essayez *GRUB2* en cas d'échec). Les paramètres du chargeur de HamzaOS ne sont pas repris par Ventoy.
- **Linux** : `lsblk` pour identifier la clé, puis `sudo dd if=hamzaos-….iso of=/dev/sdX bs=4M status=progress conv=fsync` (remplacez `sdX` par la **clé**, jamais le disque système).

### 4.4 Après le flash

- [ ] La clé s'affiche sous Windows avec une partition `HAMZAOS` ou illisible (normal en mode DD).
- [ ] Redémarrage → menu de démarrage ponctuel → entrée UEFI de la clé → menu HamzaOS → bureau.
- [ ] Retour à Windows : retirer la clé, redémarrer. Windows démarre **comme avant** (aucun disque interne n'a été écrit).
