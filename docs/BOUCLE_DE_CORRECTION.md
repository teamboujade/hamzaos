# Boucle de correction

Quand un test échoue, vous renvoyez **un rapport court et structuré** à Claude. Il corrige **uniquement le fichier concerné** du dépôt, sans régénérer le projet.

## 1. Le format à renvoyer (à copier-coller dans la conversation)

```text
Étape concernée : <Build GitHub Actions | Boot VirtualBox | Boot clé USB réel>
Symptôme exact : <écran noir | freeze | Wi-Fi absent | GPU non détecté | plantage de benchmark | ...>
Logs système utiles :
  journalctl -b -p 3 :
  <sortie>
  lspci -nnk | grep -A3 -E "VGA|3D|Network" :
  <sortie>
  dmesg | tail -n 50 :
  <sortie>
Action attendue : correctif précis du fichier concerné du dépôt GitHub, sans régénérer tout le projet.
```

## 2. Le produire automatiquement dans HamzaOS

Icône « HamzaOS - Rapport de diagnostic » ou, dans un terminal :

```bash
hamza-report --step "Boot clé USB réel" --symptom "Écran noir après le menu, puis retour au menu"
```

La commande affiche le rapport au format ci-dessus (plus les compléments utiles : modules chargés, `nmcli`, `rfkill`, `nvidia-smi`, `dkms status`, `glxinfo`, unités en échec, `hamza-selftest`), l'enregistre dans votre dossier personnel et le copie dans le presse-papiers. Pour le sortir de la machine :

- **Clé de données USB** branchée et montée : `hamza-report --usb` copie le fichier dessus.
- **Photo de l'écran** (si le système est figé) : prenez en photo les 30 dernières lignes ; ajoutez la phrase « photo, pas de copie possible ».
- Wi-Fi fonctionnel : ouvrez le fichier dans Firefox/Mousepad et copiez-collez dans la conversation.

Si la session graphique ne démarre pas : à l'écran de connexion, `Ctrl+Alt+F3`, connectez-vous (`hamza` / `live`), lancez `hamza-report`.

Pour un **échec de build GitHub Actions** : onglet *Actions* → l'exécution en rouge → artefact `hamzaos-build-logs-N` (`build-tail.log` = les 120 dernières lignes) ou copiez les lignes commençant par `E:` / `PAQUET INTROUVABLE` / `[FAIL]` du résumé.

## 3. Quel fichier sera modifié ?

| Symptôme | Fichier(s) du dépôt concerné(s) |
|---|---|
| Build : `PAQUET INTROUVABLE : xxx` | `config/package-lists/*.list.chroot` (renommer) ou `packages/optional.txt` (rendre facultatif) |
| Build : échec DKMS NVIDIA (profil nvidia seulement) | `profiles/nvidia/config/package-lists/45-nvidia.list.chroot`, `profiles/nvidia/config/hooks/live/0200-hamza-nvidia.hook.chroot` |
| Build : option `lb config` inconnue | `auto/config` |
| ISO trop grosse (> 3 Go) | `config/package-lists/*.list.chroot` (retirer des firmwares/outils), `auto/config` (compression) |
| Menu de démarrage / paramètres noyau | `auto/config` (`APPEND_LIVE`, `APPEND_FAILSAFE`) |
| Écran noir (Intel i915), gel graphique | `auto/config` (`APPEND_LIVE`), `config/package-lists/40-firmware-gpu.list.chroot`, `packages/optional.txt` (firmware-intel-graphics) |
| Écran noir, NVIDIA, PRIME (profil nvidia) | `profiles/nvidia/config/hooks/live/0200-hamza-nvidia.hook.chroot`, `profiles/nvidia/config/includes.chroot_after_packages/etc/modprobe.d/hamza-nvidia.conf` |
| Pas de son (Chromebook) | `packages/optional.txt` (firmware-sof-signed, alsa-ucm-conf), `config/package-lists/30-network-power.list.chroot` |
| Wi-Fi absent ou instable | `config/package-lists/40-firmware-gpu.list.chroot`, `etc/NetworkManager/conf.d/20-hamza.conf`, `etc/modprobe.d/hamza-wifi.conf` |
| Erreur Power Manager / luminosité | `config/package-lists/30-network-power.list.chroot`, `etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-power-manager.xml` |
| Bureau : thème, fond d'écran, panneau | `etc/skel/.config/xfce4/…`, `config/hooks/live/0300-hamza-desktop.hook.chroot`, `usr/share/backgrounds/hamza/hamza.svg` |
| Un disque interne reste inscriptible | `etc/udev/rules.d/90-hamza-windows-guard.rules`, `usr/local/sbin/hamza-ro-guard` |
| Outil `hamza-*` défaillant | `usr/local/bin/hamza-<nom>` |
| Test QEMU en échec dans la CI | `usr/local/sbin/hamza-ci-report`, `scripts/test-qemu.sh` |

(Tous les chemins `etc/…`, `usr/…` sont sous `config/includes.chroot_after_packages/`.)

## 4. Ce que Claude renvoie

Pour chaque correction : le **ou les fichiers complets modifiés**, prêts à remplacer les anciens, avec une phrase sur la cause. Appliquez :

```bash
git add -A
git commit -m "fix: <résumé>"
git push
```

GitHub Actions reconstruit l'ISO ; reprenez la checklist à l'étape concernée (`docs/CHECKLIST_ANTI_BUGS.md`). Le formulaire d'issue **« Boucle de correction HamzaOS »** (dépôt → Issues → New issue) reprend exactement ce format si vous préférez tout garder dans GitHub.
