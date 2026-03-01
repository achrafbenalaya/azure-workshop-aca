# From Terraform to Autopilot: AI-Assisted Automation for Azure Container Apps — Part 3

Most infrastructure tutorials end where Part 2 left off — you have working Terraform, a microservices architecture, and a mental model of how the pieces fit together. Then reality hits. Someone on the team pushes a Terraform change without running `terraform validate`. A new engineer copies an old module and hardcodes a subnet CIDR. The backend Container App gets deployed with `external_enabled = true` because someone missed it in review.

Part 3 is about preventing those mistakes before they happen, and automating everything else so you don't have to think about it.

We're going to wire up three things that don't usually appear in the same blog post: GitHub Copilot custom instructions (so AI understands your infrastructure conventions), GitHub Actions pipelines (so deployments are repeatable), and Managed Identities (so there are zero credentials in your codebase). By the end, your repo will be a self-documenting, self-deploying, self-securing system.

## Where we left off

Quick recap. In Part 1, we built the networking foundation: a VNet, NSGs, an Application Gateway, and a single frontend Container App behind an internal load balancer. In Part 2, we expanded to microservices: an Azure Container Registry with admin access disabled, an internal-only backend Container App (`external_enabled = false`), and frontend-to-backend wiring through an environment variable.

The architecture works. But it has three gaps that would make any senior engineer uncomfortable in production.

First, the Container Apps are still pulling from Microsoft's public registry (`mcr.microsoft.com`). Our ACR exists but nothing pushes to it and nothing pulls from it. Second, there are no credentials connecting ACR to the Container Apps — because we disabled admin access (correctly), but haven't set up the alternative yet. Third, deployments are manual. Every change requires someone to run `terraform plan` and `terraform apply` from their laptop.

Part 3 closes all three gaps.

## Teaching your AI pair-programmer to think in Terraform

Before writing a single line of automation code, we're going to do something that pays compounding dividends: teach GitHub Copilot how your project works.

If you've used Copilot in a Terraform project, you've probably noticed it generates syntactically correct HCL that's architecturally wrong. It'll suggest `admin_enabled = true` on a container registry because that's what most tutorials do. It'll hardcode resource group names instead of using references. It'll create subnets without delegations because it doesn't know you're deploying Container Apps.

Custom instructions fix this by giving Copilot persistent context about your project's rules and conventions.

### The main instructions file

Create `.github/copilot-instructions.md` in your repo root. This file is automatically loaded by Copilot Chat in VS Code, Visual Studio, and JetBrains — every time, for every conversation. No slash commands, no manual attachment.

Here's what ours looks like for this project:

```markdown
## Project Context

This is a 3-part Azure Container Apps infrastructure project using Terraform.
The architecture follows Zero Trust principles with internal-only networking.

## Architecture Rules (ALWAYS follow these)

- Container App Environment uses internal load balancer (`internal_load_balancer_enabled = true`)
- Backend Container Apps MUST use `external_enabled = false` in their ingress block
- Only the frontend Container App may use `external_enabled = true`
- All traffic from the internet enters through the Application Gateway — never directly to a Container App
- Azure Container Registry MUST have `admin_enabled = false` — use Managed Identity with AcrPull role instead
- Container images are referenced via `azurerm_container_registry.acr.login_server` — never hardcode registry URLs

## Terraform Code Style

- Provider: `azurerm ~> 4.33.0` (do NOT suggest older versions)
- Use resource references (e.g., `azurerm_resource_group.rg.name`) — never hardcode names
- Use `random_string.suffix.result` for globally unique resource names
- Every resource must include `resource_group_name` and `location` from `azurerm_resource_group.rg`
- Avoid deprecated arguments — check the latest azurerm provider docs
- Use `depends_on` only when Terraform cannot infer the dependency graph automatically

## Naming Conventions

- Resource groups: `rg-<purpose>`
- VNets: `vnet-<purpose>`
- Subnets: `snet-<purpose>`
- NSGs: `nsg-<purpose>`
- Container Apps: `ca-<service-name>`
- Container App Environment: `cae-<purpose>`

## Security Requirements

- No static credentials anywhere in the codebase
- ACR access via Managed Identity only (AcrPull role)
- Secrets go in Azure Key Vault — never in Terraform variables or environment variables
- NSG rules follow least-privilege: allow only the specific ports and CIDRs needed
```

This file is roughly 40 lines of Markdown. It takes five minutes to write. But now, every time someone on your team asks Copilot to "add a new Container App for the payment service," the generated code will use internal ingress, reference the existing Container App Environment, follow your naming conventions, and avoid admin credentials.

The key insight here is that custom instructions aren't about making Copilot smarter — they're about making it *contextual*. Copilot already knows Terraform syntax. It doesn't know your project's rules.

### Path-specific instructions for different concerns

The main instructions file covers project-wide rules. But Terraform projects have different zones of concern — networking files need different guidance than application files.

Create `.github/instructions/` and add focused instruction files:

**`.github/instructions/networking.instructions.md`**:

```markdown
---
applyTo: "**/vnet.tf,**/nsg.tf,**/dns.tf"
---
When working on networking files:
- Subnets for Container Apps MUST include a delegation block for `Microsoft.App/environments`
- The ACA subnet requires a minimum /23 CIDR range
- NSG rules: always include GatewayManager and AzureLoadBalancer inbound rules on the AppGW subnet
- Private DNS zones must be linked to the VNet with `registration_enabled = false`
```

**`.github/instructions/containers.instructions.md`**:

```markdown
---
applyTo: "**/aca.tf,**/acr.tf"
---
When working on container resources:
- Container Apps use `workload_profile_name = "Consumption"` unless dedicated compute is needed
- Backend services: `external_enabled = false`, `target_port = 80`, `transport = "auto"`
- Frontend services: inject backend URLs via `env` blocks, using the pattern `http://<backend>.ingress[0].fqdn`
- ACR: Standard SKU minimum. Never enable admin access. Future: connect via `registry` block with `identity = "System"`
- Use `min_replicas = 1` for always-on services, `min_replicas = 0` for event-driven scale-to-zero
```

The `applyTo` glob pattern is the magic — Copilot only loads these instructions when you're editing files that match. So when you're in `nsg.tf`, you get networking-specific guidance. When you're in `aca.tf`, you get container-specific guidance. No noise, no irrelevant suggestions.

### Reusable prompt files for common tasks

Your team probably does the same Terraform tasks repeatedly: adding a new Container App, creating a new subnet, writing an output block. Prompt files turn these into one-click workflows.

Create `.github/prompts/` and add prompt files for your most common operations.

**`.github/prompts/new-container-app.prompt.md`**:

```markdown
---
description: 'Scaffold a new Azure Container App following project conventions'
---
Create a new `azurerm_container_app` resource with these requirements:

1. Use the existing Container App Environment: `azurerm_container_app_environment.env`
2. Resource group and location from `azurerm_resource_group.rg`
3. Naming: `ca-<service-name>` (ask me for the service name)
4. Workload profile: Consumption
5. Ingress: ask whether this is a backend (internal) or frontend (external) service
6. If backend: `external_enabled = false`, explain that this is only reachable within the CAE
7. If frontend: add `env` block for BACKEND_API_URL pointing to the backend's internal FQDN
8. Template: placeholder image from MCR, cpu 0.25, memory 0.5Gi
9. Add a corresponding output for the app's FQDN in main.tf

Follow the naming conventions and security rules in copilot-instructions.md.
```

**`.github/prompts/terraform-review.prompt.md`**:

```markdown
---
description: 'Review Terraform code for security and best practice violations'
---
Review the selected Terraform code and check for:

1. **Security**: Any `admin_enabled = true` on registries? Any `external_enabled = true` on backend services? Any hardcoded credentials or secrets?
2. **References**: Are all resource names, locations, and resource groups using Terraform references (not hardcoded strings)?
3. **Deprecated arguments**: Flag any arguments deprecated in azurerm ~> 4.33.0
4. **Naming conventions**: Do resource names follow the `ca-`, `snet-`, `nsg-`, `rg-` patterns?
5. **Dependencies**: Are `depends_on` blocks only used where Terraform can't infer the dependency?
6. **Ingress rules**: Is every backend Container App using `external_enabled = false`?

Output findings as a checklist with ✅ or ❌ for each item.
```

In VS Code, you invoke these by typing `/` in Copilot Chat and selecting the prompt name. The prompt file becomes the instruction, and Copilot executes it in the context of your current workspace. It's like having a senior engineer's code review checklist that actually runs itself.

## Copilot coding agent: assigning Terraform tasks to AI

This is where things get interesting. GitHub's coding agent — available since mid-2025 and now GA — can work on issues autonomously. You assign an issue to Copilot, it spins up a GitHub Actions environment, reads your custom instructions and prompt files, makes changes, and opens a pull request.

For Terraform projects, this works remarkably well for certain categories of tasks:

- "Add a new Container App for the notification service" — the agent reads your custom instructions, follows your naming conventions, creates the resource with internal ingress, adds the output, and opens a PR.
- "Update all Container Apps to use 0.5 CPU instead of 0.25" — straightforward refactoring that the agent handles perfectly.
- "Add tags to all resources for cost allocation" — repetitive, mechanical, exactly what agents excel at.

To enable this, you need to make sure your `.github/copilot-instructions.md` file is thorough. The coding agent reads it just like Copilot Chat does. If your instructions say "backend Container Apps must use `external_enabled = false`," the agent will follow that rule when creating new backends.

The tasks where you still want a human: anything involving networking changes (CIDR ranges, NSG rules), provider version upgrades, or state-sensitive operations like resource renames. The agent doesn't have access to your Terraform state, so it can't predict plan output.

## Managed Identities: killing the last static credential

In Part 2, we created an ACR with `admin_enabled = false` and left a comment saying "connect via Managed Identity in Part 3." Here's that connection.

The idea is simple: instead of giving Container Apps a username and password to pull images from ACR, we give them an Azure AD identity and assign it the `AcrPull` role. The identity is managed by Azure — it's created, rotated, and destroyed automatically. There's nothing to store, nothing to leak.

Here's the Terraform to add. First, enable system-assigned managed identity on both Container Apps by adding an `identity` block:

```hcl
identity {
  type = "SystemAssigned"
}
```

Then create role assignments that grant each Container App's identity the `AcrPull` permission on the ACR:

```hcl
resource "azurerm_role_assignment" "frontend_acr_pull" {
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_container_app.app.identity[0].principal_id
}

resource "azurerm_role_assignment" "backend_acr_pull" {
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_container_app.backend.identity[0].principal_id
}
```

Finally, update the Container App definitions to use the `registry` block instead of pulling from a public registry:

```hcl
registry {
  server   = azurerm_container_registry.acr.login_server
  identity = "System"
}
```

The `identity = "System"` parameter tells Azure Container Apps to authenticate to the ACR using its own system-assigned identity. No passwords, no tokens, no environment variables. The authentication is handled entirely within the Azure control plane.

This also means your Container Apps will fail to start if the role assignment is missing or wrong — which is exactly the behavior you want. Fail closed, not open. If someone accidentally removes the `AcrPull` assignment, the app doesn't silently fall back to anonymous access — it refuses to pull the image.

## GitHub Actions: from `git push` to production

The final piece is a CI/CD pipeline that runs `terraform plan` on pull requests and `terraform apply` on merge to main. We're using OIDC (OpenID Connect) to authenticate GitHub Actions to Azure — no service principal secrets stored in GitHub.

### Setting up OIDC federation

OIDC federation lets GitHub Actions request a short-lived token from Azure AD at runtime. The token is scoped to your subscription and valid for minutes, not months. Microsoft's docs call this "workload identity federation," and it's the recommended approach for GitHub-to-Azure authentication.

You'll need to create an Azure AD app registration with federated credentials for your GitHub repository. The federated credential trusts tokens from `https://token.actions.githubusercontent.com` when the subject matches your repo and branch.

### The pipeline

Here's the structure of the workflow file (`.github/workflows/terraform.yml`):

```yaml
name: 'Terraform Plan & Apply'

on:
  pull_request:
    branches: [main]
    paths: ['**.tf']
  push:
    branches: [main]
    paths: ['**.tf']

permissions:
  id-token: write    # Required for OIDC
  contents: read
  pull-requests: write  # Post plan output to PR

concurrency:
  group: terraform-${{ github.ref }}
  cancel-in-progress: false

jobs:
  plan:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - uses: hashicorp/setup-terraform@v3
        with:
          terraform_version: '1.8.0'

      - uses: azure/login@v2
        with:
          client-id: ${{ secrets.AZURE_CLIENT_ID }}
          tenant-id: ${{ secrets.AZURE_TENANT_ID }}
          subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}

      - name: Terraform Init
        run: terraform init

      - name: Terraform Format Check
        run: terraform fmt -check -recursive

      - name: Terraform Validate
        run: terraform validate

      - name: Terraform Plan
        run: terraform plan -out=tfplan -no-color

      # Post plan summary to PR as a comment
      - name: Comment Plan on PR
        if: github.event_name == 'pull_request'
        uses: actions/github-script@v7
        with:
          script: |
            // Post truncated plan output to PR comment

  apply:
    needs: plan
    if: github.ref == 'refs/heads/main' && github.event_name == 'push'
    runs-on: ubuntu-latest
    environment: production  # Requires approval
    steps:
      - uses: actions/checkout@v4

      - uses: hashicorp/setup-terraform@v3

      - uses: azure/login@v2
        with:
          client-id: ${{ secrets.AZURE_CLIENT_ID }}
          tenant-id: ${{ secrets.AZURE_TENANT_ID }}
          subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}

      - run: terraform init
      - run: terraform apply -auto-approve
```

A few design decisions worth calling out.

The `concurrency` block prevents two Terraform runs from executing simultaneously on the same branch. Terraform state is not designed for concurrent writes — parallel runs will corrupt it. The `cancel-in-progress: false` setting means new runs queue instead of canceling in-flight ones, because you never want to interrupt a `terraform apply` mid-execution.

The `paths` filter ensures the pipeline only triggers when `.tf` files change. A README update shouldn't trigger an infrastructure deployment.

The `environment: production` on the apply job means someone has to click "Approve" in the GitHub UI before `terraform apply` runs. This is your human gate — the pipeline does the mechanical work (format, validate, plan), and a human makes the final call on whether the plan looks right.

OIDC authentication means the only secrets in your GitHub repository are the Azure AD app registration's client ID, tenant ID, and subscription ID. These are not sensitive — they're identifiers, not credentials. The actual authentication happens at runtime through token exchange. If someone exfiltrates your GitHub secrets, they get three GUIDs that are useless without a valid OIDC token from your specific GitHub repository and branch.

## What your repo looks like after Part 3

```
.
├── .github/
│   ├── copilot-instructions.md          # Project-wide AI context
│   ├── instructions/
│   │   ├── networking.instructions.md   # Path-specific: vnet, nsg, dns
│   │   └── containers.instructions.md   # Path-specific: aca, acr
│   ├── prompts/
│   │   ├── readme.prompt.md             # Generate README (from Part 1)
│   │   ├── new-container-app.prompt.md  # Scaffold new Container App
│   │   └── terraform-review.prompt.md   # Security review checklist
│   └── workflows/
│       └── terraform.yml                # CI/CD pipeline
├── aca.tf          # Frontend + Backend Container Apps (with identity blocks)
├── acr.tf          # Container Registry
├── appg.tf         # Application Gateway
├── dns.tf          # Private DNS
├── main.tf         # Outputs, Log Analytics, role assignments
├── nsg.tf          # Network Security Groups
├── provider.tf     # Provider config
├── rg.tf           # Resource Group
└── vnet.tf         # Virtual Network
```

## The security posture, end to end

Let's step back and look at what three parts of Terraform and a few config files got us.

The networking layer is locked down. Container Apps sit behind an internal load balancer in a delegated subnet. The only public entry is through the Application Gateway, which terminates HTTP and forwards to the frontend's internal FQDN via private DNS.

The application layer follows Zero Trust. The backend is platform-isolated — `external_enabled = false` means no load balancer rule exists, so there's no path to misconfigure. The frontend reaches the backend via its internal FQDN, which resolves only within the Container App Environment.

The identity layer has zero static credentials. ACR admin is disabled. Container Apps authenticate to ACR using system-assigned Managed Identities with the `AcrPull` role. GitHub Actions authenticates to Azure using OIDC federation — no service principal secrets.

The human layer is AI-augmented. Copilot custom instructions encode your project's security rules, so AI-generated code follows them by default. Prompt files automate code reviews that catch violations before they reach a PR. The CI/CD pipeline runs format, validate, and plan on every pull request, with mandatory approval before apply.

No admin passwords. No static credentials. No manual deployments. No AI-generated code that doesn't understand your architecture.

That's the end state of Part 3, and the end of this series.

## What to explore next

This project is a solid foundation, but production environments always have more knobs to turn. A few ideas worth exploring: remote state with Azure Storage and state locking, Azure Key Vault integration for application secrets (database connection strings, API keys), custom domains with managed TLS certificates on the frontend, Dapr integration for service-to-service communication (sidecars, pub/sub, state management), and monitoring with Azure Application Insights wired through the existing Log Analytics workspace.

If you've followed along through all three parts, you have a microservices platform that's network-isolated, identity-secured, AI-assisted, and pipeline-deployed. That's not a tutorial — that's a production foundation.

---

*This is Part 3 of a 3-part series on building production-ready microservices on Azure Container Apps with Terraform. [Part 1](./README.md) covers the secure networking baseline. [Part 2](./blog-part-2-microservices.md) covers ACR, internal backend, and frontend-backend wiring.*
