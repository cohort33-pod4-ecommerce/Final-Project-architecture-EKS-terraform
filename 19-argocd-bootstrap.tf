# Argo CD bootstrap: the two things that used to be done by hand after
# every rebuild.
#   1. Read access to the private k8s-file repo (was: Argo CD UI > Settings > Repositories)
#   2. The root app "astronomy-shop" (was: kubectl apply -f argocd/root-app.yaml)

variable "argocd_repo_token" {
  description = "Read-only GitHub token Argo CD uses to read the private k8s-file repo (GitHub secret ARGOCD_REPO_TOKEN)"
  type        = string
  sensitive   = true
}

variable "k8s_file_repo_url" {
  description = "Must match repoURL in k8s-file argocd/root-app.yaml exactly"
  type        = string
  default     = "https://github.com/cohort33-pod4-ecommerce/k8s-file.git"
}

# Argo CD treats any Secret with this label as a repository connection
resource "kubernetes_secret_v1" "k8s_file_repo" {
  metadata {
    name      = "k8s-file-repo"
    namespace = helm_release.argocd.namespace
    labels = {
      "argocd.argoproj.io/secret-type" = "repository"
    }
  }

  data = {
    type     = "git"
    url      = var.k8s_file_repo_url
    username = "git"
    password = var.argocd_repo_token
  }
}

# The root app, installed with the official argocd-apps chart. A Helm
# release is used because a kubernetes_manifest of kind Application would
# fail at plan time on a new cluster (the Argo CD types do not exist yet).
# Same fields as k8s-file argocd/root-app.yaml, which stays as the manual fallback.
resource "helm_release" "argocd_root_app" {
  name       = "argocd-root-app"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argocd-apps"
  namespace  = helm_release.argocd.namespace

  values = [yamlencode({
    applications = {
      astronomy-shop = {
        namespace = helm_release.argocd.namespace
        project   = "default"
        source = {
          repoURL        = var.k8s_file_repo_url
          targetRevision = "main"
          path           = "argocd/apps"
        }
        destination = {
          server    = "https://kubernetes.default.svc"
          namespace = helm_release.argocd.namespace
        }
        syncPolicy = {
          automated = {
            prune    = true
            selfHeal = true
          }
        }
      }
    }
  })]

  depends_on = [kubernetes_secret_v1.k8s_file_repo]
}
