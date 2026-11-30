# NovaSphere — infrastructure (équipe 3, 5SRC1)

Infrastructure web de NovaSphere sur AWS, décrite en Terraform et livrée par GitHub Actions :
un ALB devant un groupe d'auto-scaling de deux instances sur deux zones, en `dev` et en `prod`,
avec un secret applicatif lu au démarrage depuis Parameter Store.

- Architecture et décisions : [`ARCHITECTURE.md`](ARCHITECTURE.md)
- Secrets, IAM et scan de sécurité : [`SECURITE.md`](SECURITE.md)
- Règles de travail de l'équipe : [`CONTRIBUTING.md`](CONTRIBUTING.md)
- Fiche de cadrage : [`CADRAGE.md`](CADRAGE.md)
- Module de la pile web : [`mazighekh/terraform-aws-novasphere-web`](https://github.com/mazighekh/terraform-aws-novasphere-web)

Ce README permet de **tout redéployer de zéro**, dans l'ordre.

## Arborescence

```
.github/workflows/
  terraform-pr.yml       # PR : fmt, validate, plan dev + prod posté en commentaire
  terraform-apply.yml    # merge : apply dev, puis prod après approbation ; dérive à la demande
envs/
  dev/                   # backend.tf (clé dev), network.tf, main.tf, secrets.tf, variables.tf...
  prod/                  # mêmes fichiers ; seules la clé du backend et les variables diffèrent
scripts/
  ci-secrets.sh          # recopie les clés du lab dans les secrets GitHub
```

## 0. Prérequis

| Outil | Version | Vérification |
|---|---|---|
| Terraform | >= 1.14 | `terraform version` |
| AWS CLI | v2 | `aws --version` |
| Git | récent | `git --version` |
| GitHub CLI | récent | `gh auth status` |

Accès nécessaires : le **Learner Lab AWS Academy** du référent AWS (région `us-east-1`) et les droits
de collaborateur sur ce dépôt.

## 1. Identifiants AWS (à chaque session de lab)

1. AWS Academy > **Start Lab**, attendre le point vert.
2. **AWS Details** > **AWS CLI : Show**, copier tout le bloc `[default]`.
3. Le coller dans `~/.aws/credentials` en remplaçant l'ancien contenu :
   ```bash
   > ~/.aws/credentials
   nano ~/.aws/credentials
   ```
4. Vérifier que les clés ont des droits (`get-caller-identity` ne suffit pas : il répond même avec des
   clés révoquées) :
   ```bash
   aws s3 ls s3://novasphere-equipe3-tfstate/
   ```

Les clés expirent à la fin de la session (4 h). Une erreur `ExpiredToken`, `InvalidClientTokenId` ou
`voc-cancel-cred` signifie qu'il faut recommencer cette étape.

## 2. Bucket de state (une seule fois)

Le Learner Lab interdit de gérer le bucket avec Terraform : il est créé à la CLI.

```bash
B=novasphere-equipe3-tfstate
aws s3api create-bucket --bucket $B --region us-east-1
aws s3api put-bucket-versioning --bucket $B --versioning-configuration Status=Enabled
aws s3api put-bucket-encryption --bucket $B \
  --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
aws s3api put-public-access-block --bucket $B \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
```

Chaque environnement a sa clé : `novasphere/dev/terraform.tfstate` et `novasphere/prod/terraform.tfstate`.
Le verrou est natif (`use_lockfile = true`), sans table DynamoDB.

## 3. Secrets de la CI

**À chaque session de lab** (les clés changent) :
```bash
gh auth login                  # une seule fois par poste
./scripts/ci-secrets.sh        # AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, AWS_SESSION_TOKEN
```

**Une seule fois** (mots de passe applicatifs, un par environnement, jamais commités) :
```bash
read -s -p "Mot de passe dev : " P; echo; printf '%s' "$P" | gh secret set DB_PASSWORD_DEV --repo mazighekh/novasphere-infra
read -s -p "Mot de passe prod : " P; echo; printf '%s' "$P" | gh secret set DB_PASSWORD_PROD --repo mazighekh/novasphere-infra
unset P
gh secret list --repo mazighekh/novasphere-infra   # 5 secrets attendus
```

## 4. Déployer (chemin normal : par la CI)

Aucun `apply` ne se lance à la main : tout passe par une pull request.

```bash
git checkout main && git pull
git checkout -b feat/mon-changement
# ... modifications ...
terraform fmt -recursive
git add -A && git commit -m "Ce que fait le changement"
git push -u origin feat/mon-changement
```

1. Ouvrir la pull request : la CI lance `fmt -check`, `validate` et le `plan` de dev et de prod, puis
   **poste les deux plans en commentaire**.
2. Un autre membre relit le plan et approuve (*Files changed* > *Review changes* > *Approve*).
3. Merge : le workflow `terraform-apply` applique **dev** depuis le fichier de plan.
4. Vérifier dev (étape 6), puis approuver le déploiement **prod** (*Actions* > le run > *Review deployments*
   > *Approve and deploy*). La personne qui a déclenché le déploiement ne peut pas l'approuver elle-même.

## 5. Travailler en local (diagnostic uniquement)

Pour lire un plan ou des sorties depuis son poste, sans appliquer :

```bash
cd envs/dev                                  # ou envs/prod
cp terraform.tfvars.example terraform.tfvars # jamais commité
read -s -p "Mot de passe : " TF_VAR_db_password; echo; export TF_VAR_db_password
terraform init -reconfigure
terraform plan
terraform output
```

## 6. Vérifier

```bash
cd envs/dev && terraform output -raw alb_dns_name; echo
for i in 1 2 3 4; do curl -s http://<alb_dns_name>; echo; done
```

Attendu : `NovaSphere - dev` (ou `prod`), deux noms d'hôte différents (deux zones), et
`Secret charge : oui (xxxxxxxx)` — une empreinte, jamais la valeur. Les empreintes de dev et de prod
diffèrent : chaque environnement lit son propre secret.

Le secret n'est pas dans le state :
```bash
read -s -p "Mot de passe : " V; echo
terraform state pull | grep -c -- "$V"       # 0
unset V
```

## 7. Détecter une dérive

*Actions* > **terraform-apply** > **Run workflow**. Le job `drift` lance `plan -detailed-exitcode`
sur dev et prod : vert = aucune dérive, rouge « Dérive détectée » = l'infrastructure a été modifiée
hors de Terraform. La correction passe par une PR (ou un nouvel apply du code de `main`).

## 8. Détruire (à la fin de chaque session)

L'ALB et les instances sont facturés à l'heure.

```bash
cd envs/prod
read -s -p "Mot de passe prod : " TF_VAR_db_password; echo; export TF_VAR_db_password
TF_VAR_owner=mkh TF_VAR_environment=prod TF_VAR_instance_type=t3.small terraform destroy

cd ../dev
read -s -p "Mot de passe dev : " TF_VAR_db_password; echo; export TF_VAR_db_password
TF_VAR_owner=mkh TF_VAR_environment=dev TF_VAR_instance_type=t3.micro terraform destroy
unset TF_VAR_db_password

aws elbv2 describe-load-balancers --query 'LoadBalancers[].LoadBalancerName'                  # []
aws autoscaling describe-auto-scaling-groups --query 'AutoScalingGroups[].AutoScalingGroupName'   # []
```

La fin de session du lab arrête les instances mais **pas l'ALB** : ne jamais compter dessus.

## Dépannage

| Symptôme | Cause | Solution |
|---|---|---|
| Checks `plan` rouges, `ExpiredToken` / `AccessDenied` | Clés du lab expirées | Étape 1, puis `./scripts/ci-secrets.sh`, puis *Re-run failed jobs* |
| `Backend configuration changed` en local | Dossier `.terraform/` d'une ancienne configuration | `terraform init -reconfigure` (jamais `-migrate-state` ici) |
| `Error acquiring the state lock` | Une autre opération est en cours | Attendre ; `force-unlock` seulement après avoir vérifié que personne ne travaille |
| `502 Bad Gateway` juste après un déploiement | Instances encore en cours d'amorçage | Attendre 2 à 3 minutes |
| `Secret charge : non` | Paramètre absent ou profil d'instance incorrect | Vérifier `/novasphere/<env>/db_password` et `LabInstanceProfile` |
