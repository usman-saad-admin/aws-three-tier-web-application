# ==============================================================================
# Optional Keyless GitHub Actions Authentication via AWS IAM OIDC
# Eliminates long-lived AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY secrets.
# ==============================================================================
resource "aws_iam_openid_connect_provider" "github" {
  count = var.enable_github_oidc ? 1 : 0

  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1", "1c58a3a8518e8759bf075b76b750d4f2df264fcd"]

  lifecycle {
    precondition {
      condition     = var.github_repository != null
      error_message = "github_repository ('owner/repo') must be set when enable_github_oidc is true."
    }
  }

  tags = {
    Name = "${local.name_prefix}-github-oidc"
  }
}

# --- 1. Pull Request Read-Only Plan Role (Cannot Modify AWS Infrastructure) ---
data "aws_iam_policy_document" "github_plan_assume" {
  count = var.enable_github_oidc ? 1 : 0

  statement {
    sid     = "AllowGitHubActionsPRPlan"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github[0].arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "repo:${var.github_repository}:pull_request",
        "repo:${var.github_repository}:ref:refs/heads/main",
      ]
    }
  }
}

resource "aws_iam_role" "github_plan" {
  count = var.enable_github_oidc ? 1 : 0

  name                 = "${local.name_prefix}-gha-plan-role"
  assume_role_policy   = data.aws_iam_policy_document.github_plan_assume[0].json
  max_session_duration = 3600

  tags = {
    Name = "${local.name_prefix}-gha-plan-role"
  }
}

resource "aws_iam_role_policy_attachment" "github_plan_readonly" {
  count = var.enable_github_oidc ? 1 : 0

  role       = aws_iam_role.github_plan[0].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_iam_role_policy_attachment" "github_plan_state" {
  count = var.enable_github_oidc ? 1 : 0

  role       = aws_iam_role.github_plan[0].name
  policy_arn = aws_iam_policy.terraform_state_access.arn
}

# --- 2. Gated Environment Deploy Role (Requires GitHub Environment Approval) ---
data "aws_iam_policy_document" "github_deploy_assume" {
  count = var.enable_github_oidc ? 1 : 0

  statement {
    sid     = "AllowGitHubActionsApprovedEnvironments"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github[0].arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Strictly bound to GitHub Protected Environments (dev/prod) requiring manual approval
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "repo:${var.github_repository}:environment:dev",
        "repo:${var.github_repository}:environment:prod",
      ]
    }
  }
}

resource "aws_iam_role" "github_deploy" {
  count = var.enable_github_oidc ? 1 : 0

  name                 = "${local.name_prefix}-gha-deploy-role"
  assume_role_policy   = data.aws_iam_policy_document.github_deploy_assume[0].json
  max_session_duration = 3600

  tags = {
    Name = "${local.name_prefix}-gha-deploy-role"
  }
}

# Scoped deployment permissions covering ONLY the AWS services in CloudTrack
data "aws_iam_policy_document" "github_deploy_services" {
  count = var.enable_github_oidc ? 1 : 0

  statement {
    sid    = "AllowCloudTrackInfrastructureManagement"
    effect = "Allow"
    actions = [
      "ec2:*",
      "elasticloadbalancing:*",
      "autoscaling:*",
      "rds:*",
      "s3:*",
      "cloudfront:*",
      "secretsmanager:*",
      "kms:*",
      "logs:*",
      "cloudwatch:*",
      "sns:*",
      "cloudtrail:*",
      "ssm:GetParameter",
      "ssm:GetParameters",
      "ssm:SendCommand",
      "ssm:GetCommandInvocation",
    ]
    resources = ["*"]
  }

  # IAM management strictly limited to project-prefixed roles/policies/profiles
  statement {
    sid    = "AllowScopedProjectIAM"
    effect = "Allow"
    actions = [
      "iam:CreateRole",
      "iam:DeleteRole",
      "iam:GetRole",
      "iam:UpdateRole",
      "iam:TagRole",
      "iam:UntagRole",
      "iam:ListRolePolicies",
      "iam:ListAttachedRolePolicies",
      "iam:ListInstanceProfilesForRole",
      "iam:PutRolePolicy",
      "iam:GetRolePolicy",
      "iam:DeleteRolePolicy",
      "iam:AttachRolePolicy",
      "iam:DetachRolePolicy",
      "iam:CreateInstanceProfile",
      "iam:DeleteInstanceProfile",
      "iam:GetInstanceProfile",
      "iam:AddRoleToInstanceProfile",
      "iam:RemoveRoleFromInstanceProfile",
      "iam:TagInstanceProfile",
      "iam:PassRole",
    ]
    resources = [
      "arn:${local.partition}:iam::${local.account_id}:role/${var.project_name}-*",
      "arn:${local.partition}:iam::${local.account_id}:instance-profile/${var.project_name}-*",
    ]
  }
}

resource "aws_iam_role_policy" "github_deploy_services" {
  count = var.enable_github_oidc ? 1 : 0

  name   = "${local.name_prefix}-gha-deploy-services"
  role   = aws_iam_role.github_deploy[0].id
  policy = data.aws_iam_policy_document.github_deploy_services[0].json
}

resource "aws_iam_role_policy_attachment" "github_deploy_state" {
  count = var.enable_github_oidc ? 1 : 0

  role       = aws_iam_role.github_deploy[0].name
  policy_arn = aws_iam_policy.terraform_state_access.arn
}
