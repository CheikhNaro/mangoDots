# MangoWM — mises à jour et patchs

## Chemins

| Rôle | Chemin |
|---|---|
| Source (upstream) | `~/.config/Documentations/mangoWM` (`origin` = mangowm/mango, `fork` = CheikhNaro/mangoWM) |
| Docs (clone sparse du même dépôt) | `~/.config/Documentations/mangoWM/docs` |
| Patch perso | `~/.config/mango/patches/mangowm.patch` |
| Config perso | `~/.config/mango/config.conf` + `~/.config/mango/modules/` |
| Build | `~/.config/Documentations/mangoWM/build` |
| Installation | `/usr/bin/mango`, `/usr/bin/mmsg`, `/usr/bin/mangonag` (prefix `/usr`, sysconfdir `/etc`) |

Convention de branches : `perso-<version>` (source), `perso-<version>-docs` (docs).
Elles sont poussées sur `fork`.

## Feuille de route — nouvelle version upstream

```bash
cd ~/.config/Documentations/mangoWM

# 1. Vérifier que l'arbre est propre (aucune modif non commitée)
git status --porcelain        # doit être vide

# 2. Récupérer les tags
git fetch origin --tags

# 3. Créer la branche perso sur le nouveau tag
git switch -c perso-0.18.7 0.18.7

# 4. Tester puis appliquer le patch
git apply --check ~/.config/mango/patches/mangowm.patch
git apply         ~/.config/mango/patches/mangowm.patch

# 5. Build (le build/ existant garde prefix=/usr et sysconfdir=/etc)
meson setup build --reconfigure
meson configure build | grep -E "prefix|sysconfdir"   # doit être /usr et /etc
ninja -C build

# 6. Tester la session, puis installer
sudo ninja -C build install

# 7. Vérifier que le binaire installé est bien le build patché
cmp build/mango /usr/bin/mango && echo OK
mango -v
strings /usr/bin/mango | grep scratchpad_animation_type   # option du patch

# 8. Commit + push sur le fork
git add -A
git commit -m "perso: patchs sur 0.18.7"
git push -u fork perso-0.18.7
```

### Docs

```bash
cd ~/.config/Documentations/mangoWM/docs
git fetch origin --tags
git switch -c perso-0.18.7-docs 0.18.7
git apply --include='docs/*' ~/.config/mango/patches/mangowm.patch
git add -A && git commit -m "perso: docs 0.18.7"
git push -u fork perso-0.18.7-docs
```

## Si le patch ne s'applique plus

```bash
git apply --reject ~/.config/mango/patches/mangowm.patch
```

- Corriger à la main chaque `*.rej`, supprimer les `.rej`.
- Si un bout du patch est déjà intégré upstream : supprimer le hunk correspondant.
- Puis **régénérer le patch** (étape critique, sinon la prochaine MAJ repart de l'ancien) :

```bash
git status                     # vérifier qu'il n'y a que tes modifs
git diff > ~/.config/mango/patches/mangowm.patch
# et supprimer les .rej / .orig éventuels
```

## Bonnes pratiques

- Le patch reste **la source de vérité** de tes modifications, pas la branche.
- Ne jamais laisser de modifs non commitées avant de changer de tag.
- Après chaque correction manuelle de conflit : régénérer `mangowm.patch`.
- Toujours vérifier `mango -v` et `cmp build/mango /usr/bin/mango` après installation.
- L'ancienne version est disponible dans `git tag` + branche `perso-<ancienne>` ; rollback :
  `git switch perso-0.18.6 && ninja -C build && sudo ninja -C build install`.
- Le RPM `mangowm` n'est plus installé : l'installation source est la seule, aucun conflit.

## Contenu du patch actuel (0.19.23)

- animations fenêtre open/close avec type `grow` (`animation_type_open` /
  `animation_type_close`, `animation_duration_grow`, `animation_curve_grow`)
- animation du scratchpad (`scratchpad_animation_type=slide|fade`)
- animations des tags, layers, overview
- binding `overcircle` : ouvre/parcourt l'overview, `current_next` /
  `current_prev`, annulation par Escape, confirmation de la fenêtre cyclée
- `mmsg dispatch set_border_colors,<inactive>,<focus>` : couleurs de bordure
  à chaud (`0xRRGGBBAA`, écrasées au reload suivant)
- watcher de config : ignore `~/.cache/matugen/mango-border.conf` (les autres
  fichiers sourcés déclenchent toujours un rechargement complet)
- ajustements layout dwindle et gestion clients/moniteurs
- docs correspondantes dans `docs/`

## Couleurs de bordure Matugen

`config.conf` source `~/.cache/matugen/mango-border.conf` (écrit par le
template Matugen `mango-border`) : les couleurs sont chargées au démarrage et
lors d'un rechargement complet de Mango.

La mise à jour à chaud se fait via le `post_hook` du template
`[templates.mango-border]` dans `~/.config/matugen/config.toml` :

```ini
post_hook = '''sh -c 'f="$HOME/.cache/matugen/mango-border.conf"; mmsg dispatch "set_border_colors,$(sed -n "s/^border_color *= *//p" "$f"),$(sed -n "s/^focus_color *= *//p" "$f")" >/dev/null 2>&1 || true' '''
```

`border_color` est la couleur inactive, `focus_color` la couleur active.
Le `sh -c` évite l'erreur de syntaxe Fish (`f=...` non supporté).
`auto_reload_config=1` reste actif pour les autres fichiers de config, mais le
watcher ignore les modifications de `mango-border.conf` : pas de rechargement
complet, donc pas de saccade du curseur.
