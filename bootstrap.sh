#!/bin/bash
# Amorçage court : lit le secret de SON environnement, l'écrit dans
# /etc/novasphere/app.conf (0600, root), installe nginx et publie une page
# qui affiche l'environnement et l'état du secret.
# Le secret n'est jamais affiché ni journalisé : la sortie de l'appel SSM
# va directement dans le fichier. Seule une empreinte tronquée est publiée.
# Avec set -e, si la lecture échoue, nginx ne démarre pas : le health check
# ELB échoue et l'ASG remplace l'instance.
set -euo pipefail

ENVIRONMENT="${environment}"
REGION="${aws_region}"
SECRET_PATH="${secret_parameter_path}"
CONF_DIR=/etc/novasphere
CONF_FILE=$CONF_DIR/app.conf

umask 077
install -d -m 0700 -o root -g root "$CONF_DIR"

# Lecture du secret depuis Parameter Store grâce au profil IAM de l'instance
{
  printf 'DB_PASSWORD='
  aws ssm get-parameter --name "$SECRET_PATH" --with-decryption \
    --region "$REGION" --query Parameter.Value --output text
} > "$CONF_FILE"
chown root:root "$CONF_FILE"
chmod 0600 "$CONF_FILE"

FINGERPRINT=$(sed -n 's/^DB_PASSWORD=//p' "$CONF_FILE" | tr -d '\n' | sha256sum | cut -c1-8)

dnf install -y nginx

cat > /usr/share/nginx/html/index.html <<HTML
<!doctype html>
<html lang="fr">
<head><meta charset="utf-8"><title>NovaSphere Spaces</title></head>
<body>
  <h1>NovaSphere Spaces</h1>
  <p>Environnement : $ENVIRONMENT</p>
  <p>secret chargé : oui (empreinte : $FINGERPRINT)</p>
</body>
</html>
HTML

systemctl enable --now nginx
