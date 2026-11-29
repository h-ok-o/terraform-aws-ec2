# ---------------------------------------------------------------
# Pile web NovaSphere : SG, Launch Template, ALB, target group,
# listener, ASG. Aucun bloc provider ici : il vit dans envs/*.
# Décisions de sécurité : voir SECURITE.md du dépôt NovaSphere.
# ---------------------------------------------------------------

locals {
  name = "novasphere-${var.environment}"
}

# ---------- Security Groups ----------

resource "aws_security_group" "alb" {
  name_prefix = "${local.name}-alb-"
  description = "ALB : HTTP depuis Internet, sortie vers les instances uniquement"
  vpc_id      = var.vpc_id

  tags = { Name = "${local.name}-alb" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  #checkov:skip=CKV_AWS_260:ALB public par conception (service web exposé à Internet)
  security_group_id = aws_security_group.alb.id
  description       = "HTTP depuis Internet"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

# L'ALB ne sort que vers les instances, sur le port 80.
resource "aws_vpc_security_group_egress_rule" "alb_to_web" {
  security_group_id            = aws_security_group.alb.id
  description                  = "HTTP vers les instances uniquement"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.web.id
}

resource "aws_security_group" "web" {
  name_prefix = "${local.name}-web-"
  description = "Instances : HTTP uniquement depuis ALB, aucun SSH"
  vpc_id      = var.vpc_id

  tags = { Name = "${local.name}-web" }

  lifecycle {
    create_before_destroy = true
  }
}

# Le trafic n'est accepté que depuis le Security Group de l'ALB.
resource "aws_vpc_security_group_ingress_rule" "web_from_alb" {
  #checkov:skip=CKV_AWS_260:Faux positif, la source est le Security Group de l'ALB et non un CIDR
  security_group_id            = aws_security_group.web.id
  description                  = "HTTP depuis ALB uniquement"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.alb.id
}

# Sans NAT Gateway, les instances sortent directement.
# DNS, IMDS et NTP ne passent pas par les Security Groups.
resource "aws_vpc_security_group_egress_rule" "web_https" {
  security_group_id = aws_security_group.web.id
  description       = "HTTPS sortant (API SSM / Parameter Store, dépôts dnf)"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "web_http" {
  security_group_id = aws_security_group.web.id
  description       = "HTTP sortant (dépôts de paquets)"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

# ---------- Launch Template ----------

resource "aws_launch_template" "web" {
  name_prefix   = "${local.name}-"
  image_id      = var.ami_id
  instance_type = var.instance_type

  # Aucun key_name : pas de key pair, pas de SSH.

  iam_instance_profile {
    name = var.instance_profile_name
  }

  vpc_security_group_ids = [aws_security_group.web.id]

  # IMDSv2 exigé (socle sécurité).
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
    instance_metadata_tags      = "disabled"
  }

  # Disque racine chiffré, nom de périphérique lu depuis l'AMI.
  block_device_mappings {
    device_name = var.root_device_name

    ebs {
      volume_type           = "gp3"
      volume_size           = var.root_volume_size
      encrypted             = true
      delete_on_termination = true
    }
  }

  # Seuls le NOM de l'environnement, la RÉGION et le CHEMIN du secret
  # sont passés : ce ne sont pas des secrets.
  user_data = base64encode(templatefile("${path.module}/bootstrap.sh", {
    environment           = var.environment
    aws_region            = var.aws_region
    secret_parameter_path = var.secret_parameter_path
  }))

  # SecretVersion fait partie des données versionnées du Launch Template :
  # l'incrémenter crée une nouvelle version, ce qui déclenche l'instance
  # refresh de l'ASG et la relecture du paramètre par les nouvelles instances.
  tag_specifications {
    resource_type = "instance"
    tags = {
      Name          = "${local.name}-web"
      SecretVersion = tostring(var.secret_version)
    }
  }

  tag_specifications {
    resource_type = "volume"
    tags          = { Name = "${local.name}-web-root" }
  }

  lifecycle {
    create_before_destroy = true
  }
}

# ---------- ALB, target group, listener ----------

resource "aws_lb" "web" {
  #checkov:skip=CKV_AWS_91:Logs d'accès hors périmètre (coût et stockage S3 supplémentaires)
  #checkov:skip=CKV_AWS_150:Destroy obligatoire après chaque session du Learner Lab
  #checkov:skip=CKV2_AWS_28:WAF hors périmètre du socle (coût)
  #checkov:skip=CKV2_AWS_20:Redirection HTTPS prévue dans l'extension d'équipe
  name                       = "${local.name}-alb"
  load_balancer_type         = "application"
  security_groups            = [aws_security_group.alb.id]
  subnets                    = var.subnet_ids
  drop_invalid_header_fields = true
}

resource "aws_lb_target_group" "web" {
  #checkov:skip=CKV_AWS_378:HTTP entre ALB et instances, HTTPS dans l'extension d'équipe
  name     = "${local.name}-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = var.vpc_id

  health_check {
    path                = "/"
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "http" {
  #checkov:skip=CKV_AWS_2:HTTPS (certificat ACM, listener 443) dans l'extension d'équipe
  #checkov:skip=CKV_AWS_103:TLS dans l'extension d'équipe
  load_balancer_arn = aws_lb.web.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.web.arn
  }
}

# TODO extension HTTPS : listener 443 avec certificat ACM importé,
# et redirection 80 -> 443 (à répartir avec l'équipe).

# ---------- Auto Scaling Group ----------

resource "aws_autoscaling_group" "web" {
  name                = "${local.name}-asg"
  min_size            = var.asg_min_size
  max_size            = var.asg_max_size
  desired_capacity    = var.asg_min_size
  vpc_zone_identifier = var.subnet_ids
  target_group_arns   = [aws_lb_target_group.web.arn]

  # L'ASG remplace une instance si l'ALB la juge en échec.
  health_check_type         = "ELB"
  health_check_grace_period = 120

  launch_template {
    id      = aws_launch_template.web.id
    version = aws_launch_template.web.latest_version
  }

  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
    }
  }
}
