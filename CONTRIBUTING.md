# Règles de l'équipe NovaSphere (équipe 3)

Mazighe KHENNOUS (référent AWS) · Rayan ASLA (module, extension, suppléant AWS) · Hachemi SEBAA (référent Git / CI, sécurité)

## Git et GitHub

- `main` est protégée : **jamais de commit direct**. Tout changement passe par une branche et une pull request.
- Une branche par changement, nommée `feat/...`, `fix/...`, `docs/...` ou `chore/...`, créée depuis `main` à jour :
  `git checkout main && git pull && git checkout -b feat/mon-sujet`.
- Chaque PR a une description (quoi, pourquoi, ce qu'il faut relire) et **un relecteur**.
- **Une approbation d'un autre membre** est obligatoire ; un nouveau push annule les approbations.
- On n'approuve que si **les checks sont verts** et si on a **lu le plan** posté par la CI.
- Pas de fork, pas de force-push, pas de `pull_request_target`.
- Chacun commite depuis son poste, sous son nom (`git config user.name` / `user.email`).
- `git status` avant chaque commit : jamais de `*.tfstate`, `*.tfvars`, `.terraform/`, `*.pem`, `.env`.

## Terraform

- Aucun `terraform apply` à la main : les déploiements passent par la CI (merge → dev, approbation → prod).
- `terraform fmt -recursive` avant chaque push (la CI le vérifie).
- Le plan se lit **en entier** avant d'approuver : nombre de ressources, `destroy` inattendus, noms d'environnement.
- dev et prod ont le même code : une différence passe par une variable, jamais par un fichier qui diverge.
- State partagé dans `s3://novasphere-equipe3-tfstate`, verrou natif `use_lockfile` (pas de `dynamodb_table`, déprécié).
- **Jamais de `force-unlock`** sans avoir vérifié que personne n'a d'opération en cours.

## Module « pile web »

- Dépôt séparé `mazighekh/terraform-aws-novasphere-web`, appelé par tag (`?ref=vX.Y.Z`).
- Une version publiée **ne se modifie jamais** : une évolution = un nouveau tag
  (correctif `x.y.Z`, fonctionnalité compatible `x.Y.0`, changement incompatible `X.0.0`).
- On publie un tag seulement quand la CI du module (`fmt`, `validate`, `terraform test`) est verte sur `main`.
- Une nouvelle version est d'abord promue en dev, puis en prod, par une PR qui change le `ref`.

## Secrets

- Aucun secret dans le code, un commit, un message de commit, une capture, un log ou sur Discord.
- `db_password` n'a jamais de valeur par défaut ; il se saisit avec `read -s`.
- Les clés AWS du lab ne circulent pas entre membres : seul le référent AWS lance `scripts/ci-secrets.sh`.

## Chaque session de travail

1. Le référent AWS : **Start Lab**, nouvelles clés dans `~/.aws/credentials`, puis `./scripts/ci-secrets.sh`.
2. Coup d'œil au budget du lab (« Used $X of $50 ») ; au-delà de 45 $, on bascule sur le lab du suppléant.
3. **Fin de session : `terraform destroy` de dev et de prod**, puis vérification qu'il ne reste aucun ALB ni ASG.
   La fin de session du lab n'arrête pas l'ALB.
