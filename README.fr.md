<p align="center"><img src="images/banner.png" alt="FnVoice" width="100%"></p>

# FnVoice

*([English version](README.md))*

Une app macOS ultra simple pour transcrire ta voix en texte, directement depuis ta barre de menu.

Maintiens la touche **Fn** enfoncée et parle : tes mots s'écrivent en direct dans une petite bulle en bas de l'écran. Relâche, et le texte se colle là où se trouve ton curseur. C'est tout.

## Comment ça marche ?

1. L'app vit dans ta barre de menu (en haut à droite de ton écran)
2. Tu maintiens la touche **Fn** enfoncée
3. Tu parles, et le texte s'affiche en direct
4. Tu relâches **Fn**
5. Le texte transcrit est automatiquement collé là où tu étais en train d'écrire

Par défaut, FnVoice transcrit **sur ton Mac** avec [TinyASR](https://github.com/dkaraush/tinyasr), le modèle ouvert que Telegram a entraîné pour ses applications. C'est gratuit, ça marche sans connexion et ta voix ne quitte jamais l'ordinateur. Si tu préfères, tu peux passer à n'importe quel modèle en ligne d'[OpenRouter](https://openrouter.ai), comme AssemblyAI Universal-3.5 Pro, payé à la minute d'audio. L'app apprend aussi ton vocabulaire au fil des dictées.

Ce dépôt est un fork amélioré de [Paseru/whisper](https://github.com/Paseru/whisper) (licence MIT), qui n'est plus maintenu. Le projet a été renommé pour éviter la confusion avec le modèle Whisper d'OpenAI.

## Installation

### Prérequis

- Un Mac à puce Apple (M1 ou plus récent)
- macOS 14 (Sonoma) ou plus récent (macOS 14.2 ou plus récent pour enregistrer une réunion avec le son de l'ordinateur)
- Facultatif : une clé API OpenRouter ([en créer une ici](https://openrouter.ai/keys)) pour la relecture, les résumés de réunion et les modèles en ligne
- Pour compiler seulement : les outils en ligne de commande d'Apple et [Rust](https://rustup.rs)

### Option 1 : télécharger l'app (la plus simple)

1. Va dans [Releases](../../releases/latest) et télécharge `FnVoice.zip`.
2. Décompresse-le et glisse **FnVoice.app** dans ton dossier **Applications**.
3. L'app n'est pas signée par Apple : au premier lancement, fais un **clic droit sur FnVoice > Ouvrir**, puis confirme. Si macOS affiche « endommagée », ouvre le Terminal et tape :
   ```bash
   xattr -dr com.apple.quarantine /Applications/FnVoice.app
   ```

### Option 2 : compiler toi-même

```bash
git clone https://github.com/MhmdEssB/fnvoice.git
cd fnvoice
bash build.sh --install
```

(Il faut les outils en ligne de commande d'Apple, `xcode-select --install`, et [Rust](https://rustup.rs). Xcode n'est pas nécessaire. La première compilation récupère TinyASR à une version fixe, le compile et décompresse ses modèles. Le projet Xcode n'intègre pas le moteur local : passe par `build.sh`.)

Ensuite :

4. **Vérifie la langue parlée**
   - TinyASR transcrit une langue à la fois et ne la devine pas : choisis la tienne dans les réglages. Les modèles sont dans l'app, il n'y a rien à télécharger
   - Facultatif : entre ta clé API OpenRouter (commence par `sk-or-...`) dans les réglages pour la relecture en ligne, les résumés et les modèles en ligne

5. **Accorde les permissions**
   - **Microphone** : pour enregistrer ta voix
   - **Accessibilité** : pour coller le texte automatiquement
   - **Enregistrement audio du système** : seulement si tu veux enregistrer des réunions

## Lancer FnVoice au démarrage du Mac

Pour que FnVoice se lance automatiquement quand tu allumes ton Mac :

1. Ouvre **Réglages Système**
2. Va dans **Général** > **Ouverture**
3. Clique sur le **+** en bas de la liste
4. Cherche et sélectionne **FnVoice** dans tes Applications
5. C'est bon !

Maintenant FnVoice sera toujours prêt à t'écouter dès que tu démarres ton Mac.

## Fonctionnalités

### Le texte en direct
Maintiens **Fn** et la bulle montre ce qui est reconnu au fur et à mesure. Les mots sûrs sont nets, ceux qui peuvent encore changer sont plus pâles. Quand tu relâches, le modèle relit toute la dictée, puis le texte est collé.

Tu peux rappuyer sur Fn tout de suite : chaque dictée est collée dans l'ordre, dans l'application où tu l'as commencée. Si Fn sert à un raccourci (Fn + flèche par exemple), la dictée est annulée.

### Sur ton Mac par défaut
TinyASR couvre ici neuf langues : français, anglais, espagnol, allemand, italien, portugais, arabe, turc et chinois. Le modèle reste chargé en mémoire : aucune attente quand tu appuies sur Fn.

### Choix du modèle
Dans les réglages, tu peux aussi choisir un modèle en ligne. La liste et les tarifs viennent d'OpenRouter et se mettent à jour tout seuls. Tu peux alors choisir la langue parlée ou la laisser détecter. C'est utile pour les langues que TinyASR ne couvre pas ici. Il n'y a pas de texte en direct avec un modèle en ligne.

Les modèles compatibles avec la zéro rétention sont listés en premier. Les autres sont en bas de la liste, marqués « (incompatible) » : si tu en choisis un, OpenRouter refusera tes dictées (voir plus bas).

Les dictées trop longues pour un modèle (2 minutes pour Universal-3.5 Pro) sont découpées automatiquement.

### Vocabulaire qui apprend
- Un sigle ou un mot technique dicté deux fois est ajouté tout seul
- Dans l'historique, le crayon permet de corriger une dictée : les mots corrigés sont retenus, et l'erreur est remplacée automatiquement les fois suivantes (« N-A-S-A » devient « NASA »)
- Le menu « Vocabulaire » permet d'ajouter ou de supprimer des termes et des corrections

### Ton vocabulaire, sur ton Mac
FnVoice donne tes noms et tes sigles à TinyASR, qui les reconnaît alors plus volontiers. Les termes coupés en morceaux sont recollés après la transcription (« post gress » devient « PostgreSQL »).

### Relecture en ligne, facultative
Elle est désactivée par défaut. Si tu actives « Relire aussi en ligne avec mon vocabulaire », un petit modèle rapide d'OpenRouter relit chaque dictée avec ton glossaire, rangé par domaine, et les dictées récentes pour le contexte. Il ne remplace un mot que par un terme du glossaire qui s'en rapproche à l'oreille. Un contrôle refuse tout autre changement : dans ce cas, seules les corrections locales sont gardées.

Cette relecture ajoute environ une seconde et coûte entre 0,04 et 0,68 $ pour 1 000 dictées selon le modèle. Tu choisis ce modèle dans les réglages, avec son prix, sa vitesse et sa compatibilité zéro rétention. S'il est indisponible, FnVoice passe au suivant.

### Enregistrer une réunion
Le menu « Réunion » enregistre en même temps ton micro et le son de l'ordinateur (les autres participants d'un appel). macOS demande alors l'autorisation « Enregistrement audio du système ». Cette fonction demande macOS 14.2 ou plus récent.

L'audio est coupé en morceaux d'environ 90 secondes, à un silence, et quatre morceaux sont transcrits à la fois. Le résultat est un fichier texte dans Documents › FnVoice Meetings, avec un résumé en tête si tu l'actives dans les réglages (il passe par OpenRouter). Tu peux choisir la langue de la réunion dans le menu pendant l'enregistrement. Si la transcription échoue, l'enregistrement est conservé et le menu propose de réessayer. Tu peux continuer à dicter pendant ce temps.

### Zéro rétention, toujours active
Tout ce qui passe par Internet (transcription en ligne, relecture et résumé) ne passe que par des fournisseurs qui n'enregistrent ni ta voix ni ton texte. Ce réglage est toujours actif et ne se désactive pas.

### Historique (24h)
L'app garde un historique de tes transcriptions des dernières **24 heures**. Pratique pour retrouver un truc que t'as dicté plus tôt.

- Clique sur l'icône dans la barre de menu
- Sélectionne "Historique"
- Clique sur une transcription pour la copier

L'historique se nettoie automatiquement après 24h pour ne pas encombrer ton Mac.

### Feedback audio
Un petit son te dit quand le micro t'entend, et un autre quand tu relâches.

## Permissions requises

L'app a besoin de ces permissions pour fonctionner :

| Permission | Pourquoi ? |
|------------|-----------|
| **Microphone** | Pour enregistrer ta voix |
| **Accessibilité** | Pour coller le texte automatiquement dans n'importe quelle app |
| **Enregistrement audio du système** | Pour enregistrer le son de l'ordinateur pendant une réunion (seulement si tu utilises cette fonction) |

## Clé API OpenRouter

La clé OpenRouter est facultative : elle sert à la relecture en ligne, aux résumés de réunion et aux modèles en ligne. Pour en obtenir une :

1. Va sur [openrouter.ai/keys](https://openrouter.ai/keys)
2. Crée un compte ou connecte-toi
3. Crée une nouvelle clé API
4. Copie la clé (elle commence par `sk-or-...`)
5. Colle-la dans les réglages de FnVoice

**Note** : la transcription sur ton Mac est gratuite. Le reste est payant mais coûte très peu (0,45 $ par heure d'audio pour Universal-3.5 Pro, et environ 0,0003 $ par dictée pour la relecture). Le tarif de chaque modèle est affiché dans les réglages.

Ta clé API est stockée de façon sécurisée dans le Keychain de macOS (le même endroit où sont stockés tes mots de passe).

## Comment ça fonctionne techniquement ?

1. Quand tu appuies sur **Fn**, l'app commence à enregistrer ton micro
2. TinyASR transcrit le son au fur et à mesure et la bulle affiche le texte
3. Quand tu relâches **Fn**, il relit l'ensemble, puis ton vocabulaire est appliqué
4. Avec un modèle en ligne, le son est enregistré en WAV (16 kHz, mono) et envoyé à OpenRouter quand tu relâches
5. L'app simule un Cmd+V pour coller le texte là où tu étais

## Confidentialité

- **Audio** : avec le modèle par défaut, il ne quitte jamais ton Mac et la dictée n'est pas écrite sur le disque. Avec un modèle en ligne, il est envoyé à OpenRouter et au fournisseur du modèle choisi, puis supprimé de ton Mac. Quand une réunion est transcrite, son enregistrement va à la Corbeille : tu peux le reprendre si le texte n'est pas bon
- **Zéro rétention** : appliquée à chaque requête (transcription, relecture et résumé)
- **Clé API** : Stockée dans le Keychain macOS (chiffré)
- **Historique** : Stocké localement, supprimé après 24h
- **Vocabulaire** : stocké localement. Ses termes ne sont envoyés que si tu actives la relecture en ligne
- **Réunions** : Transcriptions enregistrées en fichiers texte dans Documents › FnVoice Meetings, sur ton Mac
- **Aucune télémétrie** : avec les réglages par défaut, l'app n'ouvre aucune connexion Internet

## Contribuer

Les PRs sont les bienvenues ! Si tu trouves un bug ou tu as une idée de feature, ouvre une issue.

## Licence

MIT. Fork de [Paseru/whisper](https://github.com/Paseru/whisper) (© 2024 Hyrak), voir [LICENSE](LICENSE). Le moteur local est [TinyASR](https://github.com/dkaraush/tinyasr) de Telegram (Apache 2.0), qui utilise [Silero VAD](https://github.com/snakers4/silero-vad) (MIT).
