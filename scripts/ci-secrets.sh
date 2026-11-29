#!/usr/bin/env bash
# Recopie les identifiants de session du Learner Lab dans les secrets du depot GitHub.
# A lancer par le referent AWS apres chaque Start Lab (cles collees dans ~/.aws/credentials).
# Les valeurs ne sont jamais affichees : elles passent par l'entree standard de gh.
set -euo pipefail

REPO="${REPO:-mazighekh/novasphere-infra}"
BUCKET="${BUCKET:-novasphere-equipe3-tfstate}"

# Verifie que les cles ont encore des droits (get-caller-identity ne suffit pas : voc-cancel-cred)
aws s3 ls "s3://$BUCKET" >/dev/null || { echo "Cles expirees : Start Lab puis recoller ~/.aws/credentials" >&2; exit 1; }

for k in aws_access_key_id aws_secret_access_key aws_session_token; do
  v=$(aws configure get "$k")
  [ -n "$v" ] || { echo "Cle $k absente de ~/.aws/credentials" >&2; exit 1; }
  printf '%s' "$v" | gh secret set "$(echo "$k" | tr '[:lower:]' '[:upper:]')" --repo "$REPO"
done

echo "Secrets AWS mis a jour sur $REPO"
