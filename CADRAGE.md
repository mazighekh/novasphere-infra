# Fiche de cadrage d'équipe (séance 8)

**Équipe :** Équipe 3 — NovaSphere  **Classe :** 5SRC1

| Membre | Rôle | Compte GitHub |
|---|---|---|
| Mazighe KHENNOUS | Référent AWS (Learner Lab de l'équipe), propriétaire des dépôts | `mazighekh` |
| Rayan ASLA | Module « pile web » (dépôt du module, tags) et extension `terraform test` ; suppléant AWS | `rynlaa` |
| Hachemi SEBAA | Référent Git / CI (workflows GitHub Actions, relectures), sécurité (checkov, `SECURITE.md`) et `README.md` | `HachemiSebaa` |

**Learner Lab de l'équipe (référent AWS) :** Mazighe KHENNOUS  **Suppléant :** Rayan ASLA

**Dépôts publics :** projet `mazighekh/novasphere-infra` ; module `mazighekh/terraform-aws-novasphere-web` ;
collaborateurs : les trois membres et l'intervenant, personne d'autre (ils accèdent aux secrets de la CI).

## Le contexte

NovaSphere est une startup SaaS dont l'équipe reprend l'infrastructure web. Les instances servent une page
statique (nginx) qui affiche le nom de l'environnement, le nom d'hôte de l'instance et l'état du secret
applicatif (« secret chargé : oui » ou empreinte tronquée `sha256sum | cut -c1-8`, jamais la valeur).
Deux environnements : `dev` (t3.micro, on y teste) et `prod` (t3.small, déployé seulement après validation
en dev et approbation). Région `us-east-1`, dans le Learner Lab du référent AWS.

## L'extension choisie (une seule)

- [ ] HTTPS
- [ ] Administration sans SSH
- [ ] Base de données (RDS)
- [ ] Image préconstruite (Packer)
- [ ] Configuration par Ansible
- [ ] Second service derrière l'ALB
- [x] **Tests de module (terraform test)**
- [ ] Autre

**Ce qu'elle exige en plus du socle :** des fichiers `tests/*.tftest.hcl` dans le dépôt du module
(validations des variables, présence d'IMDSv2, Security Group web limité au SG de l'ALB, `min_size >= 2`),
exécutés avec un `mock_provider "aws"` et lancés automatiquement par la CI à chaque pull request du module.
Ressources AWS supplémentaires : aucune. Coût horaire : 0 $. Temps estimé : 4 à 6 h.

## Ce que l'équipe écarte, et pourquoi

- **NAT Gateway** : facturée à l'heure ; instances en subnets publics, fermées par leurs Security Groups.
- **Workspaces** : la cible dépend d'un état invisible du terminal ; répertoires `envs/dev` et `envs/prod`.
- **Rôle IAM dédié** : `iam:CreateRole` est refusé dans le lab ; `LabInstanceProfile` est utilisé et la
  politique idéale (lecture de `/novasphere/<env>/*` uniquement) est écrite dans `SECURITE.md`.
- **Fédération OIDC** : création du fournisseur refusée dans le lab ; écrite dans
  `ci_oidc_compte_classique.tf.exemple` et expliquée, la CI utilise les identifiants de session du lab.
- **SSH et paire de clés** : aucun port 22 ouvert, pas d'`aws_key_pair` ; amorçage par le script de démarrage.
- **HTTPS, RDS, Packer, second service** : ressources supplémentaires ou services possiblement refusés par
  le lab, pour un temps que le socle réclame.


## Validation

Validée par l'intervenant le ________ : [ ] telle quelle [ ] réduite à : ________________________

Signature de l'équipe : ______________________ Signature de l'intervenant : ______________________
