# Sécurité — NovaSphere (équipe 3)

## 1. Les secrets et où ils vivent

| Secret | Où il vit | Qui le lit |
|---|---|---|
| Mot de passe applicatif dev | Parameter Store `/novasphere/dev/db_password`, `SecureString` (chiffré KMS) | Les instances dev, au démarrage |
| Mot de passe applicatif prod | Parameter Store `/novasphere/prod/db_password`, `SecureString` | Les instances prod, au démarrage |
| Valeur transmise à Terraform | Secrets GitHub `DB_PASSWORD_DEV` / `DB_PASSWORD_PROD` → `TF_VAR_db_password` | Terraform, en écriture seule |
| Identifiants AWS de la CI | Secrets GitHub `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` | Les workflows GitHub Actions |

**Là où le secret n'est jamais** : le code, le `tfstate`, le plan, le script de démarrage (`user_data`),
l'historique Git, les logs de la CI, les pages web.

### Comment c'est obtenu

- `variable "db_password"` est déclarée **`ephemeral = true`**, **sans valeur par défaut** : Terraform
  peut l'utiliser mais ne l'écrit ni dans le plan ni dans le state.
- `aws_ssm_parameter` utilise **`value_wo`** (attribut en écriture seule) : la valeur est envoyée à AWS
  puis oubliée. Le plan affiche `value_wo = (write-only attribute)`.
- **`value_wo_version`** : comme Terraform ne conserve pas la valeur, il ne peut pas voir qu'elle a
  changé. Incrémenter ce numéro est le seul signal qui déclenche la réécriture (rotation).
- `sensitive = true` **ne suffit pas** : il masque l'affichage, mais la valeur reste en clair dans le state.
- La CI reçoit la valeur depuis un secret GitHub, que GitHub masque (`***`) dans les logs.
- L'instance lit **son** paramètre au démarrage avec les droits de son profil d'instance (IMDSv2
  obligatoire), l'écrit dans `/etc/novasphere/app.conf` (droits `0640`) et n'affiche qu'une empreinte
  tronquée (`sha256sum | cut -c1-8`).

### Preuves (déploiement du 30/11/2026, par la CI)

| Vérification | Résultat |
|---|---|
| `terraform state pull \| grep -c <mot de passe dev>` dans `envs/dev` | `0` |
| `terraform state pull \| grep -c <mot de passe prod>` dans `envs/prod` | `0` |
| Page dev | `Secret charge : oui (87274af0)` |
| Page prod | `Secret charge : oui (97f08b12)` — empreinte différente : chaque environnement lit son propre secret |
| `git log -p --all` | aucune valeur de mot de passe |

## 2. La politique IAM que l'instance devrait avoir

Le Learner Lab refuse `iam:CreateRole` (erreur `AccessDenied` constatée en séance 5). Les instances
utilisent donc **`LabInstanceProfile`**, fourni par le lab, dont les droits sont **plus larges** que nécessaire.

Sur un vrai compte, l'instance aurait un rôle dédié avec cette seule politique (moindre privilège) :

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "ssm:GetParameter",
      "Resource": "arn:aws:ssm:us-east-1:<ID_DU_COMPTE>:parameter/novasphere/dev/*"
    }
  ]
}
```

(`/novasphere/prod/*` pour les instances de prod.) Aucune action `*`, aucune ressource `*`.
Le paramètre est chiffré avec la clé KMS gérée par AWS (`alias/aws/ssm`), dont le déchiffrement est
autorisé implicitement pour un appelant qui a le droit `ssm:GetParameter` sur ce paramètre.

Vérification sans créer le rôle, avec le simulateur de politiques IAM :

```bash
aws iam simulate-custom-policy \
  --policy-input-list file://politique-dev.json \
  --action-names ssm:GetParameter \
  --resource-arns arn:aws:ssm:us-east-1:<ID_DU_COMPTE>:parameter/novasphere/dev/db_password \
                  arn:aws:ssm:us-east-1:<ID_DU_COMPTE>:parameter/novasphere/prod/db_password \
  --query 'EvaluationResults[].[EvalResourceName,EvalDecision]' --output table
```

Résultat attendu : `dev` → `allowed`, `prod` → `implicitDeny`.

**Risque résiduel accepté dans le lab** : avec `LabInstanceProfile`, une instance dev pourrait lire le
secret de prod. Ce n'est pas acceptable en production : c'est la première chose à corriger sur un vrai compte.

## 3. CI : clés de session ou fédération OIDC

| | Learner Lab (ce projet) | Vrai compte (cible) |
|---|---|---|
| Mécanisme | Clés de session de 4 h stockées en secrets GitHub, recopiées par `scripts/ci-secrets.sh` | Fédération OIDC : GitHub obtient un jeton temporaire par exécution, via `sts:AssumeRoleWithWebIdentity` |
| Secret stocké | Oui (3 clés) | **Aucun** |
| Durée de vie | 4 h, ou jusqu'à la fin de la session | Une exécution de workflow |
| Qui peut l'utiliser | Tout collaborateur qui modifie un workflow | Uniquement les workflows de `repo:mazighekh/novasphere-infra:*` (condition `sub`) |
| Statut | En place | Décrit dans `envs/*/ci_oidc_compte_classique.tf.exemple`, création refusée dans le lab |

**Mesures qui limitent le risque des clés stockées** :
- dépôt limité aux trois membres et à l'intervenant ;
- `permissions:` minimales dans chaque workflow (`contents: read`, `pull-requests: write` seulement pour commenter) ;
- déclencheur `pull_request`, **jamais `pull_request_target`** (qui exécuterait du code non relu avec les secrets) ;
- `main` protégée : PR obligatoire, une approbation, checks obligatoires, règles appliquées au propriétaire ;
- environnement `prod` protégé par une approbation, avec `prevent self-review` ;
- `scripts/ci-secrets.sh` n'affiche jamais une valeur (transmise à `gh` par l'entrée standard).

## 4. Réseau et instances

- Aucun port 22, aucune paire de clés : les instances sont amorcées par leur script de démarrage.
- Le Security Group des instances accepte le port 80 **uniquement depuis le Security Group de l'ALB**
  (référence, pas de CIDR) : une instance n'est pas joignable directement, même avec son IP publique.
- IMDSv2 obligatoire (`http_tokens = "required"`) sur le Launch Template.
- L'ALB rejette les en-têtes HTTP invalides (`drop_invalid_header_fields = true`).
- Le module VPC prend en charge le Security Group par défaut du VPC et le laisse sans règle.
- Le bucket de state est versionné, chiffré (AES256) et bloque tout accès public.

Ces points sont aussi vérifiés automatiquement par les tests du module (`terraform test`) : IMDSv2,
aucun CIDR ni port 22 sur le SG des instances, au moins deux instances.

## 5. Scan checkov

Commandes (à relancer après chaque évolution) :
```bash
checkov -d envs/dev --framework terraform --compact
checkov -d ~/terraform-aws-novasphere-web --framework terraform --compact
```

Chaque résultat `FAILED` est soit corrigé, soit justifié. Un choix assumé se documente, il ne s'ignore pas.

| Règle | Ressource | Traitement | Justification |
|---|---|---|---|
| CKV_AWS_79 | `aws_launch_template.web` | Corrigé | IMDSv2 obligatoire (`http_tokens = "required"`) |
| CKV_AWS_131 | `aws_lb.web` | Corrigé | `drop_invalid_header_fields = true` |
| CKV_AWS_260 | `aws_security_group.alb` | Accepté (`#checkov:skip` dans le code) | ALB public : le port 80 doit être ouvert à Internet ; les instances restent fermées (SG chaîné) |
| CKV_AWS_382 | `module.web.aws_security_group.web` | Accepté | Les instances doivent sortir vers Internet (paquets, Parameter Store) : pas de NAT Gateway (facturée à l'heure), elles passent par l'Internet Gateway. Aucune entrée n'est ouverte. |
| CKV_AWS_382 | `module.web.aws_security_group.alb` | Accepté (à resserrer) | Sortie ouverte par simplicité. Amélioration possible dans le module : limiter la sortie de l'ALB au SG des instances, port 80. |
| CKV_AWS_130 | `module.vpc.aws_subnet.public` | Accepté | `map_public_ip_on_launch = true` voulu dans `network.tf` : sans IP publique et sans NAT, une instance n'atteint ni les paquets ni Parameter Store. Elle reste inaccessible de l'extérieur (SG chaîné sur l'ALB, aucun port 22). |
| CKV_AWS_2, CKV_AWS_103, CKV2_AWS_20, CKV_AWS_378 | `module.web.aws_lb_listener.http`, `aws_lb_target_group.web`, `aws_lb.web` | Accepté | ALB en HTTP seulement : pas de nom de domaine ni de certificat ACM dans le lab. Sur un vrai compte : listener HTTPS (TLS 1.2 minimum) et redirection du port 80. |
| CKV_AWS_91 | `module.web.aws_lb.web` | Accepté | Les journaux d'accès demandent un bucket S3 dédié avec sa politique : hors périmètre du lab. À activer sur un vrai compte. |
| CKV_AWS_150 | `module.web.aws_lb.web` | Accepté | La protection contre la suppression bloquerait `terraform destroy`, or `CONTRIBUTING.md` impose de détruire à la fin de chaque session. À activer en production. |
| CKV2_AWS_28 | `module.web.aws_lb.web` | Accepté | Un WAF est facturé et dépasse le cadre du projet. À prévoir pour un ALB exposé en production. |
| CKV2_AWS_12 | `module.vpc.aws_vpc.this` | Accepté (faux positif probable) | Le module VPC gère le Security Group par défaut (`manage_default_security_group = true`) et le laisse sans règle ; checkov ne le voit pas car la ressource est conditionnelle. |
| CKV_AWS_337 | `aws_ssm_parameter.db_password` | Accepté | Le paramètre est chiffré avec la clé gérée par AWS (`alias/aws/ssm`), pas avec une clé KMS dédiée. Une clé dédiée (CMK) permettrait de contrôler qui déchiffre ; à prévoir sur un vrai compte. |
| CKV_TF_1 | modules `web` et `vpc` | Accepté | Les modules sont figés sur une version (tag `v1.0.0`, `~> 6.0`) et non sur un hash de commit. Un tag peut être déplacé : c'est le risque accepté, l'épinglage par hash serait plus sûr. |

Résultat du scan : 104 contrôles réussis, 14 en échec (tous traités ci-dessus), 1 ignoré (`CKV_AWS_260`).
Le module est analysé tel qu'il est appelé par `envs/dev` (`--download-external-modules true`, version `v1.0.0`).

## 6. Historique : la fuite de la séance 5

En séance 5, une version volontairement vulnérable (valeur par défaut, `value` classique, mot de passe
dans `user_data`) a été déployée pour **prouver les trois fuites** : code, state et `user_data`.
Elle n'a jamais été commitée (`git log -p --all` ne contient pas la valeur). La valeur de démonstration
est considérée comme compromise : elle reste dans les anciennes versions de state de l'ancien bucket
d'exercice `novasphere-tfstate-mkh`, qui n'est pas utilisé par le projet et doit être supprimé
(versions comprises). Le projet utilise un bucket neuf, `novasphere-equipe3-tfstate`, et des mots de
passe différents.
