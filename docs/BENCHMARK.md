# Protocole de benchmark équitable : Windows 11 (SSD) vs HamzaOS (clé USB)

Objectif : comparer **la même machine**, avec **les mêmes réglages**, sous deux systèmes. Chaque différence non maîtrisée est une cause d'écart que vous attribueriez à tort au système.

Règle d'or : **un seul paramètre change entre les deux séries : le système d'exploitation.**

## 0. Réglages pour le Celeron N4100 (Intel UHD 600)

Cette machine a un GPU intégré de 12 unités d'exécution et probablement 4 Go de RAM. Les réglages « confortables » du reste de ce document (Heaven en High, Minecraft à 16 chunks et 4 Go de JVM, shaders) donneraient quelques FPS, avec des écarts noyés dans le bruit. Utilisez ces valeurs à la place, **identiques sur les deux systèmes** ; les valeurs d'origine restent entre parenthèses pour un PC plus puissant.

| Test | Réglage N4100 | Valeur d'origine |
|---|---|---|
| Heaven : qualité / tessellation / AA | **Low** / **Disabled** / **Off** | High / Normal / Off |
| Heaven : résolution | **1280×720** plein écran (même mode des deux côtés) | Native |
| Minecraft : mémoire JVM | **min 1536 / max 1536 Mo** (la machine doit garder de la RAM pour le système) | 4096 / 4096 Mo |
| Minecraft : distance d'affichage / simulation / graphismes | **8** / **5** / **Rapides** | 16 / 8 / Détaillés |
| Minecraft : résolution | **1280×720** plein écran | Native |
| Shaders | **Facultatif** : pack le plus léger, distance d'affichage 6. Sous 5 FPS moyens, arrêtez, notez « injouable » des deux côtés et ne comparez pas | Pack au choix |
| Thermique | Boucle Heaven de **15 min** ; ce modèle est probablement **sans ventilateur** : le bridage thermique est attendu, relevez-le | idem |
| Windows | Ces mesures ne valent que si Windows est installé sur cette machine (sinon, comparez HamzaOS à un autre état de la même machine, par exemple ChromeOS avec un autre outil, hors de ce protocole) | |

Le but sur cette machine est de mesurer un **écart relatif** stable (3 passes, médiane), pas d'atteindre 60 FPS.

## 1. Conditions communes

| # | Condition | Windows 11 | HamzaOS |
|---|---|---|---|
| 1 | Alimentation | Chargeur branché | Chargeur branché (`hamza-bench-prep status` affiche « secteur ») |
| 2 | Profil d'énergie | `Prepare-WindowsBenchmark.ps1 -Action On` (Performances élevées) | `hamza-bench-prep on` (gouverneur `performance`) |
| 3 | Résolution et fréquence | Native (ex. 1920×1080 @ 60 Hz), échelle 100 % | Identique, vérifiée par `xrandr --current` |
| 4 | Mode d'affichage | Plein écran | Plein écran, compositeur coupé par `hamza-bench-prep on` |
| 5 | Synchronisation verticale | **Désactivée** dans chaque programme (Minecraft : VSync off ; Heaven : `Vsync` désactivé) ; dans l'*Intel Graphics Command Center* si installé | **Désactivée** : lancer avec `vblank_mode=0 <commande>` (Mesa), et VSync off dans le jeu |
| 6 | GPU utilisé | GPU unique (Intel UHD 600) : rien à choisir. Vérifier dans le Gestionnaire des tâches que le GPU 0 est bien celui qui travaille. (Portable Optimus : panneau NVIDIA par programme) | GPU unique : `hamza-gpu status` doit citer Mesa Intel UHD 600. (Profil nvidia : `prime-run` devant chaque commande) |
| 7 | Applications en arrière-plan | Fermées (navigateur, OneDrive, antivirus en analyse) | Aucune (session live) |
| 8 | Température de départ | Machine au repos 5 min, **CPU ≤ 45 °C** relevé (HWiNFO64) | Idem, relevé avec `sensors` ou `hamza-monitor` |
| 9 | Répétitions | **3 passes** par test, on garde la **médiane** ; la 1ʳᵉ passe sert de chauffe si l'écart > 5 % | idem |
| 10 | Même java et même launcher pour Minecraft | Prism Launcher + Java 21 (ou celui que Prism télécharge) | Prism Launcher + même Java |
| 11 | Entre deux passes | 3 minutes de pause (refroidissement, ventilateurs au ralenti) | idem |

Avant chaque série, notez la fiche : Windows → `Prepare-WindowsBenchmark.ps1 -Action Info` ; HamzaOS → `hamza-bench-prep info`.

## 2. Outils

| Besoin | Windows | HamzaOS |
|---|---|---|
| Benchmark GPU | Unigine **Heaven 4.0** (<https://benchmark.unigine.com/heaven>) | Unigine Heaven 4.0 pour Linux (`Unigine_Heaven-4.0.run`) |
| Journal de frametimes | **PresentMon** (console) ou CapFrameX | **MangoHud** (`hamza-install-minecraft mangohud`) |
| Températures / fréquences | **HWiNFO64** (mode *sensors only*, journalisation CSV) | `hamza-monitor` (CSV) |
| Statistiques FPS | `python hamza-fps-stats windows.csv` | `hamza-fps-stats linux.csv` |
| Minecraft | Prism Launcher | Prism Launcher (`hamza-install-minecraft`) |

Sous HamzaOS, téléchargez Heaven et le jeu dans la session live : tout vit **en RAM** (voir §7). Prévoir ≈ 600 Mo (Heaven) + 1,5 à 2 Go (Prism, Java, jeu) : avec 4 Go de RAM, **faites les tests Heaven et Minecraft dans deux sessions séparées** (redémarrer entre les deux) et téléchargez Heaven avant de lancer Minecraft.

`hamza-fps-stats` lit aussi bien MangoHud que PresentMon : les définitions (moyenne, pire/meilleure seconde, 1 % low) sont **identiques** des deux côtés.

## 3. Test 1 : Unigine Heaven 4.0

Réglages à saisir **à l'identique** dans la fenêtre de lancement (*Settings*) :

| Réglage | Valeur |
|---|---|
| API | **OpenGL** (les deux systèmes ; ne comparez pas DirectX à OpenGL) |
| Qualité | **High** (N4100 : **Low**, voir §0) |
| Tesselation | **Normal** (N4100 : **Disabled**) |
| Anti-aliasing | **Off** |
| Stéréo 3D | **Disabled** |
| Plein écran | **Coché** |
| Résolution | **Native** (N4100 : 1280×720), identique des deux côtés |

Procédure :

1. Windows : *Run* → onglet **Benchmark** (ou touche **F9**). Attendez la fin (26 scènes, ≈ 4 min).
2. HamzaOS : extraire (`chmod +x Unigine_Heaven-4.0.run && ./Unigine_Heaven-4.0.run`), puis
   `cd Unigine_Heaven-4.0 && vblank_mode=0 ./heaven` (profil nvidia : `__GL_SYNC_TO_VBLANK=0 prime-run ./heaven`). Mêmes réglages, **F9**.
3. À la fin, relevez : **Score, FPS moyen, FPS min, FPS max**. Faites une capture d'écran du résultat (touche *F12* dans Heaven).
4. 3 passes ; médiane.

## 4. Test 2 : Minecraft Java, vanilla

Préparation **identique** (monde et options) sur les deux systèmes :

1. Prism Launcher : même version de Minecraft (la dernière version stable au jour du test, notée dans la fiche), instance vanilla. Mémoire JVM : **min 4096 / max 4096 Mo** dans les paramètres de l'instance (Celeron N4100 : 1536 Mo, voir §0).
2. Nouveau monde : nom `bench`, **graine `hamza2026`** (texte, donc hachée de la même façon partout), mode **Créatif**, difficulté **Pacifique**, type par défaut, triche autorisée.
3. Options vidéo : **distance d'affichage 16** (N4100 : 8, §0), distance de simulation 8 (N4100 : 5), graphismes **Détaillés** (N4100 : Rapides), lissage de l'éclairage **max**, nuages **rapides**, particules **toutes**, **VSync désactivée**, **limite de FPS : illimitée**, FOV 70, plein écran **activé (F11)**.
4. Dans le monde, commandes : `/time set day`, `/gamerule doDaylightCycle false`, `/gamerule doWeatherCycle false`, `/gamerule doMobSpawning false`, puis `/tp @s 0 100 0 0 15`. Appuyez sur **F1** pour masquer l'interface.
5. **Phase A, statique (120 s)** : ne touchez à rien, caméra fixe. Mesure du coût de rendu constant.
6. **Phase B, vol (120 s)** : maintenez **W** en vol créatif (double saut pour voler), direction constante, vitesse de vol par défaut : charge de chunks continue.

Capture des FPS :

**HamzaOS (MangoHud)**. Dans Prism : *Instance → Settings → Custom commands → Wrapper command* (commande d'enrobage) : `mangohud`. *Environment variables* : `MANGOHUD_CONFIG` = `output_folder=/home/hamza/fps,log_duration=120,toggle_logging=Shift_L+F2,no_display`. Lancez avec le lanceur « NVIDIA ». Au début de chaque phase, appuyez sur **Maj+F2** : 120 s sont enregistrées, dans `/home/hamza/fps/`.

**Windows (PresentMon console)**, dans une invite administrateur, avant de basculer sur le jeu :

```text
PresentMon.exe --process_name javaw.exe --output_file C:\bench\mc_win_A.csv --timed 120 --delay 8 --terminate_after_timed
```

(PresentMon 1.x utilise un seul tiret : `-process_name`, `-output_file`, `-timed`, `-terminate_after_timed`.) Le délai de 8 s vous laisse le temps de revenir dans le jeu.

Dépouillement (même commande des deux côtés ; 10 s de chauffe ignorées) :

```bash
hamza-fps-stats ~/fps/<journal>.csv --skip 10 --duration 110
python hamza-fps-stats C:\bench\mc_win_A.csv --skip 10 --duration 110     # Windows, Python 3 installé
hamza-fps-stats windows.csv linux.csv --label Windows --label Linux       # tableau comparatif + ratio
```

Relevez **FPS min / moyen / max** de la phase A et de la phase B. Le « 1 % low » est un indicateur de saccades à conserver.

## 5. Test 3 : Minecraft avec shaders

Même monde, mêmes coordonnées, mêmes options que le test 2, plus :

1. Instance **Fabric** avec les mêmes versions de **Sodium** et **Iris Shaders** sur les deux systèmes (même version de Minecraft que le test 2).
2. **Le même fichier de pack de shaders** (copié, pas retéléchargé), même profil de qualité, même résolution de rendu. Notez nom et version du pack.
3. Après le premier chargement des shaders (compilation), laissez **60 s** de chauffe avant la mesure.
4. Mêmes phases A (120 s) et B (120 s), même capture, même dépouillement.

Les shaders sont dominés par le GPU : c'est le test le plus sensible au pilote graphique. Sur l'UHD 600, attendez-vous à des FPS très bas (voir §0).

## 6. Test 4 : stabilité et thermique (10 à 15 minutes)

1. Lancez **Heaven en boucle** (*Run*, sans arrêt) à la résolution du test 1, plein écran, pendant **15 minutes**.
2. En parallèle :
   - HamzaOS : `hamza-monitor -i 2 -d 900 -o ~/thermique.csv` (terminal avant de lancer Heaven ; résumé affiché à la fin).
   - Windows : HWiNFO64 en mode capteurs seuls, journalisation CSV activée ; relevez les colonnes *Maximum* : CPU Package, GPU Temperature, et les indicateurs *Thermal Throttling* / *Performance Limit – Thermal*.
3. Relevez : **température max CPU**, **température max GPU**, **fréquences moyennes**, **événements de bridage thermique**, plantage ou gel (oui/non), et le FPS Heaven des 2 premières et 2 dernières minutes (dérive).

## 7. Limites connues, à écrire sous vos résultats

- **Clé USB vs SSD (latence d'E/S)** : le démarrage et le premier lancement des applications sont plus lents sur clé ; les FPS en régime établi sont, eux, lus depuis la RAM (le système est en cache, les fichiers de jeu sont dans l'overlay RAM). L'option `toram` supprime l'écart de chargement.
- **Écriture en RAM** : tout fichier créé en session live (jeu, mondes, journaux) consomme de la mémoire. Évitez de remplir plus de la moitié de la RAM ; la partition `persistence` ou un second disque USB de données résout le problème.
- **Mode fenêtré vs plein écran** : mesurez **uniquement en plein écran** des deux côtés. En fenêtré sous Linux, le compositeur coûte plus que sous Windows (et la copie PRIME avec le profil nvidia).
- **Pilotes** : Mesa (Linux) et pilote Intel (Windows) peuvent différer (version, optimisations Heaven/OpenGL). Notez les versions dans la fiche.
- **Java** : une JVM différente change les résultats de Minecraft. Utilisez la **même** version majeure des deux côtés.
- **Variation naturelle** : sur un portable, deux passes identiques diffèrent de 2 à 5 %. Un écart inférieur à cette plage n'est **pas** une différence.
- **Thermique** : un PC plus chaud au départ bridera plus tôt (très sensible sur un N4100 sans ventilateur). Respectez la pause de 3 minutes.

## 8. Modèle de résultats

Copiez `bench/results-template.md` et complétez :

| Test | Réglages à garder identiques | Windows 11 (SSD) | HamzaOS (clé USB) | HamzaOS / Windows |
|---|---|---|---|---|
| Unigine Heaven 4.0 | OpenGL, High, Tess. Normal, AA off, plein écran, résolution native | Score : [ ] / FPS moy : [ ] / min : [ ] / max : [ ] | Score : [ ] / FPS moy : [ ] / min : [ ] / max : [ ] | [ ] % |
| Minecraft vanilla, phase A (statique) | Même version, distance 16, VSync off, graine `hamza2026` | FPS min / moy / max : [ ] | FPS min / moy / max : [ ] | [ ] % |
| Minecraft vanilla, phase B (vol) | idem | FPS min / moy / max : [ ] | FPS min / moy / max : [ ] | [ ] % |
| Minecraft shaders, phase A | Même pack, même résolution | FPS min / moy / max : [ ] | FPS min / moy / max : [ ] | [ ] % |
| Minecraft shaders, phase B | idem | FPS min / moy / max : [ ] | FPS min / moy / max : [ ] | [ ] % |
| Stabilité et thermique (15 min) | Heaven en boucle | CPU max : [ ] °C / GPU max : [ ] °C / bridage : [ ] / plantage : [ ] | CPU max : [ ] °C / GPU max : [ ] °C / bridage : [ ] / plantage : [ ] | — |

Les crochets vides sont à **remplir avec vos mesures** : ils représentent des résultats que seul votre PC peut produire.
