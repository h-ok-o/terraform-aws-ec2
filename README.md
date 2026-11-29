# terraform-aws-ec2

Pile web NovaSphere : Security Groups, Launch Template, ALB, target group,
listeners HTTP (redirection 301) et HTTPS, import du certificat dans ACM et
Auto Scaling Group. Aucun bloc provider.

Le module ne configure pas les instances (pas de `user_data`). nginx et le
secret applicatif sont posés par Ansible, via SSM, depuis le dépôt NovaSphere
(`ansible/`). Les instances se retrouvent grâce au tag
`aws:autoscaling:groupName` (= sortie `asg_name`).

## Durcissement

- Aucun SSH, aucune key pair.
- IMDSv2 exigé, hop limit 1, tags IMDS désactivés.
- Volume racine gp3 chiffré (nom de périphérique lu depuis l'AMI).
- Instances : entrée 80 depuis le SG de l'ALB uniquement, sortie 80/443.
- ALB : sortie 80 vers le SG des instances uniquement, en-têtes invalides rejetés.
- HTTPS terminé sur l'ALB (politique TLS 1.3/1.2 par défaut), port 80 redirigé
  en 301 vers HTTPS. La clé privée du certificat arrive en variable éphémère et
  part en écriture seule (`private_key_wo`) : ni plan ni state.

## Entrées

| Nom | Défaut | Description |
|---|---|---|
| `environment` | — | `dev` ou `prod` |
| `vpc_id` | — | VPC cible |
| `subnet_ids` | — | Au moins 2 sous-réseaux publics |
| `ami_id` | — | AMI Amazon Linux 2023 standard (agent SSM inclus) |
| `root_device_name` | — | `data.aws_ami.*.root_device_name` |
| `instance_profile_name` | — | Profil IAM (SSM + lecture du paramètre) |
| `instance_type` | `t3.micro` | |
| `root_volume_size` | `8` | Gio, 8 minimum |
| `asg_min_size` / `asg_max_size` | `2` / `3` | |
| `health_check_type` | `ELB` | `ELB` ou `EC2` |
| `health_check_grace_period` | `600` | Doit couvrir démarrage + SSM + passage d'Ansible |
| `certificate_body` | — | Certificat PEM (public) |
| `certificate_private_key` | — | Clé privée PEM, **éphémère** |
| `certificate_chain` | `null` | Chaîne PEM |
| `certificate_version` | `1` | Compteur de rotation de la clé |
| `ssl_policy` | `ELBSecurityPolicy-TLS13-1-2-2021-06` | |

## Sorties

`alb_dns_name`, `target_group_arn`, `asg_name`, `alb_security_group_id`,
`web_security_group_id`, `launch_template_id`, `certificate_arn`.

## Migration depuis v1.x

Les entrées `secret_parameter_path`, `aws_region` et `secret_version` sont
supprimées avec le script d'amorçage. La rotation du secret se fait en
relançant le playbook Ansible.
