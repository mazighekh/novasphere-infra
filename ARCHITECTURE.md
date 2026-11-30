# Architecture — NovaSphere (équipe 3)

Ce document décrit ce qui est déployé, pourquoi, et ce que l'équipe a écarté.
Le « comment déployer » est dans `README.md`, la sécurité dans `SECURITE.md`.

## 1. Vue d'ensemble

```mermaid
flowchart TB
    user([Internet]) -->|HTTP 80| alb

    subgraph vpc["VPC novasphere-&lt;env&gt; — 10.0.0.0/16 (module terraform-aws-modules/vpc)"]
        alb["ALB novasphere-&lt;env&gt;<br/>SG alb : 80 depuis 0.0.0.0/0"]
        subgraph a["Subnet public us-east-1a — 10.0.1.0/24"]
            i1["Instance AL2023<br/>nginx"]
        end
        subgraph b["Subnet public us-east-1b — 10.0.2.0/24"]
            i2["Instance AL2023<br/>nginx"]
        end
        alb -->|80, SG web : source = SG alb| i1
        alb -->|80, SG web : source = SG alb| i2
    end

    asg["ASG min 2 / max 4<br/>health check ELB, instance refresh"] -.gère.-> i1
    asg -.gère.-> i2
    i1 -->|ssm:GetParameter au démarrage| ssm[("Parameter Store<br/>/novasphere/&lt;env&gt;/db_password<br/>SecureString")]
    i2 --> ssm
    igw["Internet Gateway<br/>(pas de NAT Gateway)"] --- vpc
```

Chaque environnement (`dev`, `prod`) possède sa propre copie complète de ce schéma :
son VPC, son ALB, son ASG, son secret et son state.

| Élément | dev | prod |
|---|---|---|
| Répertoire | `envs/dev` | `envs/prod` |
| State | `s3://novasphere-equipe3-tfstate/novasphere/dev/terraform.tfstate` | `.../novasphere/prod/terraform.tfstate` |
| Type d'instance | `t3.micro` | `t3.small` |
| Secret | `/novasphere/dev/db_password` | `/novasphere/prod/db_password` |
| Déploiement | automatique au merge sur `main` | après `dev`, derrière l'approbation de l'environnement GitHub `prod` |

Les deux répertoires ont **le même code** : seules la clé du backend (`backend.tf`) et les variables
(`terraform.tfvars` en local, `TF_VAR_*` dans la CI) diffèrent.

## 2. Les composants

| Composant | Où | Rôle |
|---|---|---|
| Backend de state | bucket S3 `novasphere-equipe3-tfstate` (versionné, chiffré, accès public bloqué) | state partagé de l'équipe, verrou natif `use_lockfile` |
| Réseau | module public `terraform-aws-modules/vpc/aws` `~> 6.0` (`network.tf`) | VPC, 2 subnets publics sur 2 zones, Internet Gateway |
| Pile web | module de l'équipe `mazighekh/terraform-aws-novasphere-web` appelé par tag (`main.tf`) | SG chaînés, Launch Template, ALB, target group, listener, ASG, script de démarrage |
| Secret | `aws_ssm_parameter` en `value_wo` (`secrets.tf`) | mot de passe applicatif, écrit sans jamais entrer dans le state |
| Image | `data "aws_ami"` Amazon Linux 2023 | AWS CLI préinstallée pour lire le secret au démarrage |
| CI/CD | `.github/workflows/terraform-pr.yml` et `terraform-apply.yml` | plan en commentaire de PR, apply au merge, prod protégée, dérive |

### Le module « pile web »

- **Entrées** : `environment` (validé : `dev` ou `prod`), `vpc_id`, `subnet_ids` (au moins 2), `ami_id`,
  `instance_type`, `instance_profile_name`, `min_size` (validé : au moins 2), `max_size`.
- **Sorties** : `alb_dns_name`, `target_group_arn`, `asg_name`.
- **Pas de bloc `provider`** : le module reçoit celui de l'environnement qui l'appelle.
- **Versions** : `v1.0.0` (pile web), `v1.1.0` (tests, formatage incorrect, à ne pas utiliser),
  `v1.1.1` (tests corrigés). Une version publiée n'est jamais modifiée : une correction = un nouveau tag.

### Le démarrage d'une instance

1. L'ASG lance l'instance à partir du Launch Template (IMDSv2 obligatoire, profil `LabInstanceProfile`).
2. Le script de démarrage installe nginx et lit `/novasphere/<env>/db_password` avec les droits du profil
   d'instance. La valeur est écrite dans `/etc/novasphere/app.conf` (droits `0640`), jamais affichée.
3. La page affiche l'environnement, le nom d'hôte et « Secret chargé : oui » avec une empreinte
   tronquée (`sha256sum | cut -c1-8`).
4. Le health check de l'ALB (`/`, code 200) passe au vert ; une instance qui échoue est remplacée par l'ASG.

## 3. La chaîne de livraison

```mermaid
flowchart LR
    pr["Pull request"] --> ci1["terraform-pr<br/>fmt -check, validate,<br/>plan dev + prod"]
    ci1 --> com["Plan posté<br/>en commentaire"]
    com --> rev["Relecture<br/>+ 1 approbation"]
    rev --> merge["Merge sur main"]
    merge --> dev["apply-dev<br/>plan -out puis apply"]
    dev --> gate{"Environnement prod<br/>approbation d'un autre membre"}
    gate --> prod["apply-prod"]
    manual["Run workflow (manuel)"] --> drift["drift<br/>plan -detailed-exitcode"]
```

- `main` est protégée : PR obligatoire, 1 approbation, approbations annulées si nouveau push,
  pas de force-push, checks `fmt` et `plan` obligatoires, règles appliquées au propriétaire.
- Environnement GitHub `prod` : relecteurs requis, `prevent self-review`, déploiement depuis `main` uniquement.
- L'apply se fait **depuis le fichier de plan** : ce qui est appliqué est exactement ce qui a été planifié.
- `concurrency` empêche deux déploiements simultanés ; le verrou S3 protège en plus le state.
- Le job `drift` signale toute modification faite à la main (code de sortie 2 = dérive).

## 4. Les décisions et les alternatives écartées

| Décision | Alternative écartée | Pourquoi |
|---|---|---|
| Répertoires `envs/dev` et `envs/prod` | Workspaces | Avec les workspaces, la cible dépend d'un état invisible du terminal (`workspace select`) ; avec des répertoires, elle se lit dans le chemin |
| Un seul `main`, promotion par la CI | Une branche par environnement | Les branches divergent ; ici le même code est promu, seules les variables changent |
| Verrou natif S3 `use_lockfile = true` | Table DynamoDB (`dynamodb_table`) | Déprécié par HashiCorp au profit du verrou natif |
| Bucket de state créé à la CLI | Bucket géré par Terraform | Le Learner Lab refuse la ressource ; et un state ne doit pas gérer son propre bucket |
| Module VPC du registre | Écrire le VPC à la main | Module standard, documenté et maintenu ; valeurs par défaut lues dans l'onglet Inputs |
| Subnets publics, sans NAT Gateway | Subnets privés + NAT Gateway | La NAT Gateway est facturée à l'heure ; les instances restent fermées par leurs Security Groups |
| SG web dont la source est le SG de l'ALB | Port 80 ouvert par CIDR | Seul l'ALB peut joindre les instances, même si leur IP publique est connue |
| Aucun port 22, pas de paire de clés | SSH depuis l'IP de l'équipe | Amorçage par script de démarrage ; moins de surface d'attaque, aucune clé à gérer |
| Amazon Linux 2023 | Debian 12 | AWS CLI et agent SSM préinstallés : script de démarrage plus court |
| IMDSv2 obligatoire | IMDSv1 autorisé | Protège les identifiants du profil d'instance contre les attaques par rebond (SSRF) |
| Secret en `value_wo` + variable `ephemeral` | `value` classique ou variable `sensitive` | `sensitive` masque l'affichage mais stocke la valeur en clair dans le state |
| `LabInstanceProfile` | Rôle IAM dédié au moindre privilège | `iam:CreateRole` refusé dans le lab ; la politique idéale est écrite dans `SECURITE.md` |
| Clés de session du lab en secrets GitHub | Fédération OIDC | Création du fournisseur OIDC refusée dans le lab ; décrite dans `ci_oidc_compte_classique.tf.exemple` |
| Type d'instance passé par `TF_VAR_instance_type` | Valeur en dur dans chaque environnement | Les répertoires restent identiques ; la CI fournit la valeur propre à chaque environnement |
| HTTP seul | HTTPS (ACM, listener 443) | Hors socle, et pas l'extension choisie |

## 5. L'extension : tests de module

Six tests `terraform test` dans `tests/pile_web.tftest.hcl` du dépôt du module, exécutés avec un
`mock_provider "aws"` (aucune ressource AWS, coût nul) par la CI du module à chaque PR et à chaque push :

| Test | Vérifie |
|---|---|
| `imdsv2_obligatoire` | `http_tokens = "required"` sur le Launch Template |
| `asg_minimum_deux_instances` | `min_size >= 2` et `health_check_type = "ELB"` |
| `sg_web_sans_cidr_ni_ssh` | aucun CIDR et aucun port 22 sur le SG des instances |
| `refuse_environnement_inconnu` | la validation refuse `environment = "staging"` |
| `refuse_une_seule_instance` | la validation refuse `min_size = 1` |
| `refuse_un_seul_subnet` | la validation refuse un seul subnet |

## 6. Coûts et limites

- **Coût** : l'ALB et les instances sont facturés à l'heure. Les deux environnements sont détruits
  (`terraform destroy`) à la fin de chaque session de travail ; le bucket S3 reste (coût négligeable).
- **Limites dues au Learner Lab** (détaillées dans `SECURITE.md`) : `LabInstanceProfile` a des droits
  plus larges que nécessaire ; la CI utilise des clés de session de 4 h stockées en secrets GitHub ;
  la région est imposée (`us-east-1`).
- **Hors périmètre** : HTTPS, base de données, montée en charge automatique (l'ASG garde une capacité fixe).
