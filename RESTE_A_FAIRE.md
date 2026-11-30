# Reste à faire — équipe 3 (fiche de la séance 9)


## Ce qui est terminé

| Élément | Preuve |
|---|---|
| Backend S3 partagé, versionné, chiffré, verrou natif | `s3://novasphere-equipe3-tfstate`, `envs/*/backend.tf` |
| Module « pile web » publié par tag | `terraform-aws-novasphere-web` `v1.0.0`, `v1.1.1` |
| dev et prod isolés (même code, state séparé) | `envs/dev`, `envs/prod` |
| VPC deux zones (module du registre, sans NAT) | `envs/*/network.tf` |
| Secret en écriture seule, absent du state | `grep -c` = 0 en dev et en prod (30/11) |
| CI : plan en commentaire de PR | `terraform-pr.yml`, PR #7 |
| CI : apply dev au merge, prod après approbation | `terraform-apply.yml`, run du 30/11 |
| Extension : tests de module en CI | `tests/pile_web.tftest.hcl`, 6 tests verts |
| `main` protégée, checks obligatoires, environnement `prod` protégé | Réglages du dépôt |
| Documents | `README.md`, `ARCHITECTURE.md`, `SECURITE.md`, `CONTRIBUTING.md`, `CADRAGE.md` |

## Ce qui reste

| Tâche | Responsable | Échéance | Fait |
|---|---|---|---|
| Promouvoir le module `v1.0.0` → `v1.1.1` en dev puis prod (plan attendu : aucun changement) | Rayan | | [ ] |
| Tester le job de dérive (modification manuelle d'un SG, puis *Run workflow*) | Hachemi | | [ ] |
| Compléter le tableau checkov de `SECURITE.md` avec tous les résultats | Hachemi | | [ ] |
| Supprimer l'ancien bucket d'exercice `novasphere-tfstate-mkh` (versions comprises) | Mazighe | | [ ] |
| Recopier la validation de l'intervenant dans `CADRAGE.md` | Mazighe | | [ ] |
| Préparer la PR de démonstration (changement visible sur la page) | Tous | | [ ] |
| Répéter la démo de 7 minutes, chacun pilotant chaque partie | Tous | | [ ] |
| Poser le tag `rendu-final` après vérification (`plan` vide sur dev et prod) | Mazighe | | [ ] |

