# ExternalDNS: writes a Route 53 record for every Ingress host
# (shop, argocd, grafana, jaeger, prometheus, logs), pointing at the
# NGINX load balancer. After a rebuild the records follow the new load
# balancer by themselves, so nobody edits DNS by hand.
#
# Needs the hosted zone from bootstrap/ to exist first.

data "aws_route53_zone" "main" {
  name = var.dns_zone_name
}

# ---- IAM role for ExternalDNS (via EKS Pod Identity, like the EBS driver) ----
resource "aws_iam_role" "external_dns" {
  name = "${var.cluster_name}-external-dns-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })
}

resource "aws_iam_role_policy" "external_dns" {
  name = "external-dns"
  role = aws_iam_role.external_dns.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["route53:ChangeResourceRecordSets"]
        Resource = [data.aws_route53_zone.main.arn]
      },
      {
        Effect = "Allow"
        Action = [
          "route53:ListHostedZones",
          "route53:ListResourceRecordSets",
          "route53:ListTagsForResources",
        ]
        Resource = ["*"]
      },
    ]
  })
}

resource "aws_eks_pod_identity_association" "external_dns" {
  cluster_name    = aws_eks_cluster.eks.name
  namespace       = "external-dns"
  service_account = "external-dns"
  role_arn        = aws_iam_role.external_dns.arn
}

# ---- ExternalDNS itself ----
resource "helm_release" "external_dns" {
  name             = "external-dns"
  repository       = "https://kubernetes-sigs.github.io/external-dns/"
  chart            = "external-dns"
  namespace        = "external-dns"
  create_namespace = true

  values = [yamlencode({
    provider       = { name = "aws" }
    serviceAccount = { name = "external-dns" }
    env            = [{ name = "AWS_DEFAULT_REGION", value = var.aws_region }]
    domainFilters  = [var.dns_zone_name]
    sources        = ["ingress"]
    policy         = "sync"
    # Same owner on every rebuild, so a new cluster can update the
    # records the old one wrote
    txtOwnerId = var.cluster_name
  })]

  depends_on = [
    aws_eks_addon.pod_identity_agent,
    aws_eks_pod_identity_association.external_dns,
    aws_iam_role_policy.external_dns,
    helm_release.nginx_ingress,
  ]
}

variable "dns_zone_name" {
  description = "Route 53 hosted zone (created in bootstrap/) that ExternalDNS manages"
  type        = string
  default     = "emperioautos.online"
}
