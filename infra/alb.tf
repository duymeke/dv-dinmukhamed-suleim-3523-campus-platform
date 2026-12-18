# Application Load Balancer: the only internet-facing component.
# ALB :80 -> Traefik (k3s ingress, port 80 on every node) -> app Service.

#trivy:ignore:AVD-AWS-0053 The ALB must be public: it is the app's entry point
resource "aws_lb" "app" {
  name                       = "dv-suleim-3523-alb" # ALB names are max 32 chars
  load_balancer_type         = "application"
  internal                   = false
  security_groups            = [aws_security_group.alb.id]
  subnets                    = aws_subnet.public[*].id
  drop_invalid_header_fields = true
  idle_timeout               = 60

  tags = {
    Name = "${var.prefix}-alb"
  }
}

resource "aws_lb_target_group" "nodes" {
  name     = "dv-suleim-3523-nodes"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.main.id

  health_check {
    path                = "/healthz"
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 3
    timeout             = 5
  }

  tags = {
    Name = "${var.prefix}-tg"
  }
}

resource "aws_lb_target_group_attachment" "nodes" {
  for_each         = { server = aws_instance.server.id, agent = aws_instance.agent.id }
  target_group_arn = aws_lb_target_group.nodes.arn
  target_id        = each.value
  port             = 80
}

#trivy:ignore:AVD-AWS-0054 Learner Lab has no domain/ACM certificate, so plain HTTP; HTTPS is listed as future work
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.nodes.arn
  }
}
