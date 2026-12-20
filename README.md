[日本語](#japanese) | [English](#english)

<a id="japanese"></a>

# aws-to-azure-terraform-migration

既存の AWS 基盤（ALB + EC2 2台 + CloudWatch 監視）を Microsoft Azure へ移行する個人開発プロジェクト。

| 観点 | 内容 |
|---|---|
| 目的 | AWS で構築済みの Web 基盤を、AWS の構成を 1:1 で写すのではなく Azure の設計モデルに合わせて再設計し、Terraform で再現可能な形で移行する |
| 設計・実装したもの | 要件定義書・基本設計書の作成、Azure Terraform（Application Gateway / Backend VM 2台・Zone 分散 / NSG / NAT Gateway / Azure Monitor・Log Analytics・Alert・Workbook）の module 構成での実装 |
| AI の活用 | Claude Code による Terraform 実装と、Codex による独立コードレビューを分担させたクロスレビュー体制。要件・設計・スコープ・レビュー指摘の採否・最終承認は開発者本人が担当 |
| 現在のステータス | Static Review 完了（GO）。`terraform plan` / `apply` と Azure 実環境検証は後続工程 |

> 現行の AWS Terraform ソースコードは著作権上の理由により本リポジトリへ転載しない。本リポジトリでは構成・移行方針・Azure 実装・テスト方針を示す。

## 公開ドキュメント

| ドキュメント | 内容 |
|---|---|
| [要件定義書](docs/requirements/AWS_to_Azure_Migration_Requirements.pdf) | 移行の目的・対象範囲・対象外・非機能要件 |
| [基本設計書](docs/design/AWS_to_Azure_Migration_Basic_Design.pdf) | ネットワーク・セキュリティ・監視/ログ・Terraform 構成・テスト方針 |
| [AI-Assisted Development & Review Process](docs/AI_ASSISTED_DEVELOPMENT.md) | AI と開発者の役割分担、開発・レビューの進め方 |
| [AI Code Review Report](docs/reviews/AI_CODE_REVIEW_REPORT.md) | AI レビューの指摘内容、採否の判断、対応結果 |

## 開発プロセスと役割分担

```
要件定義 → 基本設計 → Claude Code による Terraform 実装 → Codex による独立レビュー
  → 開発者による指摘内容・スコープ判断 → 修正・再レビュー → Final Cross Review → Static Review GO
```

| 役割 | 担当 |
|---|---|
| 要件定義・基本設計・スコープ決定・レビュー指摘の採否・最終承認 | **開発者本人** |
| Terraform 実装・修正 | Claude Code |
| 独立コードレビュー | Codex |

- AI が自動的に設計・判断したプロジェクトではない。AI はレビュー指摘を出すが、そのまま機械的に反映せず、要件・基本設計・Azure 仕様・プロジェクトスコープに照らして開発者が採否を決めた（例: 指摘を採用しつつ、HTTPS・WAF・Private Endpoint 等のスコープ拡張は行わない）。
- 実装担当とレビュー担当の AI を分け、同じ AI が自分の出力をレビューする構成にしていない。
- レビューの詳細は [AI-Assisted Development & Review Process](docs/AI_ASSISTED_DEVELOPMENT.md) と [AI Code Review Report](docs/reviews/AI_CODE_REVIEW_REPORT.md) を参照。

### Static Review 結果

| 項目 | 結果 |
|---|---|
| P0（plan 前に修正必須） | 0 |
| P1（plan 前の修正を強く推奨） | 0 |
| `terraform fmt -recursive -check` | Success |
| `terraform validate` | Success |
| Final Verdict | **GO** |

> Static Review の GO は、コード・設計の静的確認の結果であり、Azure 実環境での動作確認の完了を意味しない。`terraform plan` / `apply` および Azure 実環境での検証（[テスト手順](#テスト手順実機検証)）は後続工程で実施する。

## 構成概要

インターネットからの HTTP/80 を Application Gateway で受信し、Backend Subnet 上の 2 台の Azure VM へ転送する。
Backend VM は Public IP を持たず、Inbound は Application Gateway 経由のみ、Outbound は NAT Gateway 経由とする。
監視・ログ・通知は Azure Monitor / Log Analytics / Action Group で行い、Azure Monitor Workbook で可視化する。

```
Internet ──HTTP/80──> Application Gateway (Standard_v2, 10.0.1.0/24)
                              │ HTTP/80
                              ▼
                      Backend Subnet (10.0.3.0/24) ──Outbound──> NAT Gateway ──> Internet / Azure Monitor
                       ├─ VM01 (Zone 1, Ubuntu 24.04, Public IPなし)
                       └─ VM02 (Zone 2, Ubuntu 24.04, Public IPなし)

Azure Monitor Agent + DCR (Syslog) ──> Log Analytics ──> Alert ──> Action Group ──> Email
Azure Monitor Workbook（VM / Application Gateway / Alert / Log Error の統合ビュー）
```

| リソース | 内容 |
|---|---|
| Region | Japan East |
| VNet | 10.0.0.0/16 |
| Subnet | Application Gateway 専用 10.0.1.0/24、Backend 10.0.3.0/24 |
| Application Gateway | Standard_v2、Capacity 1、HTTP/80 Listener、Backend Pool（VM01 / VM02）、HTTP Health Probe |
| Backend VM | Azure B-series × 2、Ubuntu Server 24.04 LTS、SSH公開鍵認証のみ、System Assigned Managed Identity、cloud-init で Python HTTP Server を起動 |
| NSG | Application Gateway Subnet / Backend Subnet にそれぞれ関連付け |
| NAT Gateway | Backend Subnet の Outbound 通信用 |
| 監視 | Log Analytics、AMA + DCR（Syslog）、Metric Alert、Log Search Alert、Action Group（Email）、Workbook |

対象外: Database（Subnet / NSG 含む）、HTTPS / 証明書、Remote Backend、CI/CD、WAF、Autoscaling、Private Endpoint。

### Backend NSG（Inbound）

Backend へのアプリケーション通信は Application Gateway からの転送のみ許可する。
NSG 既定ルール `AllowVNetInBound`（65000）により AppGW 以外の VNet 内リソースからの通信が許可されるため、それより高い優先度で明示的に拒否する。

| 優先度 | ルール | 内容 |
|---|---|---|
| 100 | Allow-AppGW-HTTP-Inbound | AppGW Subnet → Backend TCP/80 Allow（転送・Health Probe） |
| 200 | Deny-Internet-HTTP-Inbound | Internet → Backend TCP/80 Deny |
| 210 | Deny-Internet-SSH-Inbound | Internet → Backend TCP/22 Deny |
| 4000 | Allow-AzureLoadBalancer-Inbound | AzureLoadBalancer Allow（既定ルール相当。Azure プラットフォーム通信を Deny-VNet より前に明示許可） |
| 4096 | Deny-VNet-Inbound | VirtualNetwork → Backend 全通信 Deny（既定 AllowVNetInBound より優先） |

Outbound は NSG 既定ルールのまま（NAT Gateway 経由で Azure Monitor / OS パッケージ取得）。

### 監視の意味づけ

| Alert / 表示 | Metric / データ | 意味 |
|---|---|---|
| `*-agw-response-5xx-high` | `ResponseStatus`（HttpStatusGroup=5xx） | Application Gateway を経由してクライアントへ返却された 5xx レスポンス |
| `*-agw-backend-response-5xx-high` | `BackendResponseStatus`（HttpStatusGroup=5xx） | Backend が Application Gateway へ返した 5xx レスポンス |
| `*-agw-unhealthy-hosts` | `UnhealthyHostCount` | Health Probe で異常と判定された Backend 数 |
| `*-ama-heartbeat-missing` | Log Analytics `Heartbeat` | AMA が Azure Monitor と正常に通信していること |
| `*-log-error-<pattern>` | Log Analytics `Syslog` | Syslog に対象エラーパターンが出力されたこと |

- AMA Heartbeat は「AMA が正常に通信していること」を確認する監視であり、`journald → rsyslog → AMA → Syslog` のログ収集経路全体を保証するものではない。rsyslog 停止や DCR 設定不備で Syslog が届かない場合でも Heartbeat は正常となり得るため、Syslog の実ログ到着は別途テストで確認する。
- Log Search Alert（Heartbeat / Error Pattern）は、新規 Workspace でデータ到着前に作成時の query validation が失敗しないよう `skip_query_validation = true` としている。そのため KQL の正しさと Alert 発報は Azure 実環境で必ず確認する。

## ディレクトリ構成

```
.
├── docs/
│   ├── requirements/             # 要件定義書（PDF）
│   ├── design/                   # 基本設計書（PDF）
│   ├── reviews/                  # AI Code Review Report
│   └── AI_ASSISTED_DEVELOPMENT.md
├── envs/
│   └── dev/                      # Root Module（環境固有値は terraform.tfvars に集約）
│       ├── versions.tf
│       ├── providers.tf
│       ├── main.tf
│       ├── variables.tf
│       ├── outputs.tf
│       └── terraform.tfvars.example
└── modules/
    ├── network/                  # Resource Group、VNet、Subnet、NAT Gateway
    ├── security/                 # NSG、NSG ルール、Subnet 関連付け
    ├── compute/                  # NIC、VM、cloud-init
    ├── application_gateway/      # Public IP、Application Gateway、Backend Pool 関連付け
    └── monitoring/               # Log Analytics、AMA、DCR、Alert、Action Group、Workbook
```

### Module 間の主要な依存関係

Terraform は dependency graph に基づき、依存のないリソースを並列に作成する。Module 単位で完全な直列順序になるわけではなく、主な依存関係は以下のとおり。

- `network` → `security`: Subnet に NSG を関連付ける
- `network` → `security` → `compute`: NIC は NAT Gateway と Backend NSG の関連付け後の Subnet ID を参照する（NAT Gateway / NAT Public IP → NAT Public IP 関連付け → Backend Subnet NAT 関連付け → Backend NSG 関連付け → NIC → VM）
- `security` → `application_gateway`: AppGW は NSG（GatewayManager 等の Azure 必須ルールを含む）関連付け後の AppGW Subnet ID を参照する
- `compute` → `application_gateway`: Backend Pool に VM の NIC を関連付ける
- `compute` / `application_gateway` → `monitoring`: VM / AppGW を Alert・AMA・DCR・Workbook の対象とする

## 前提条件

- Terraform >= 1.6
- AzureRM Provider ~> 4.0
- Azure CLI（`az login` 済み）
- SSH 公開鍵

## デプロイ手順

> 本フェーズでは `terraform apply` を実施しない。以下は後続の検証フェーズで使用する手順。

```bash
cd envs/dev

# 1. 変数ファイルを作成し、実値を設定する（Git 管理対象外）
cp terraform.tfvars.example terraform.tfvars

# 2. Azure 認証（Subscription ID はコードに記載せず環境変数で指定する）
az login
export ARM_SUBSCRIPTION_ID="<subscription-id>"

# 3. 初期化・静的確認
terraform init
terraform fmt -recursive -check ../..
terraform validate

# 4. 計画・適用（保存 plan は .gitignore の *.tfplan に一致する名前とし、Git に追加しない）
terraform plan -out=dev.tfplan
terraform apply dev.tfplan
```

`vm_size`、`vm_zones`、`appgw_zones` は Japan East での対応状況・価格を確認して plan 前に確定する。
`vm_zones` は重複不可、かつ `vm_count` 以上の要素数とする（各 VM を異なる Zone に配置するため。validation / precondition で確認）。

## テスト手順（実機検証）

### VM 内操作の方針

Backend VM は Public IP を持たず、Internet からの SSH（TCP/22）も許可しない（設計変更しない）。
VM 内での操作が必要な試験は **Azure Run Command** で実行する。

```bash
RG=$(terraform output -raw resource_group_name)
VM=<backend_vm_names の値（例: zhou-3tier-dev-vm-01）>

az vm run-command invoke -g "$RG" -n "$VM" \
  --command-id RunShellScript --scripts "<実行するコマンド>"
```

CPU 負荷試験は、上記の `RG` / `VM` を設定した Bash で次のコマンドを実行する。`--scripts` を単一引用符で囲み、`$()` を操作端末側で展開せず、リモート VM 側で評価する。

```bash
az vm run-command invoke -g "$RG" -n "$VM" \
  --command-id RunShellScript \
  --scripts 'for i in $(seq $(nproc)); do timeout 600 yes > /dev/null & done; wait'
```

CPU 負荷は `timeout` により最大 10 分で自動終了する。実行中は同じ VM へ別の Run Command を送らず、自動終了を待つ。

### 試験項目

| 観点 | 実行方法 | 期待結果 | 復旧方法 |
|---|---|---|---|
| 疎通確認 | `curl http://<appgw_public_ip>/` を複数回実行 | VM01 / VM02 のホスト名が返る | - |
| セキュリティ確認 | Portal / CLI で Backend NIC・NSG を確認 | Backend VM に Public IP がなく、Internet から直接アクセスできない | - |
| Heartbeat 到着確認 | Log Analytics で `Heartbeat \| where TimeGenerated > ago(15m) \| summarize max(TimeGenerated) by Computer` | 全 Backend VM の Heartbeat が到着している | - |
| Syslog 実ログ到着確認 | Run Command: `logger -t simple-web "syslog arrival test"` → Log Analytics で `Syslog \| where SyslogMessage has "arrival"` | 実行した VM の Syslog レコードが到着する（`journald → rsyslog → AMA → Syslog` 経路の確認） | - |
| Error Pattern Alert 発報確認 | Run Command: `logger -t simple-web "error test"` | `*-log-error-error` Alert が発報し、Email を受信する | 自動解決（auto mitigation）を待つ |
| CPU 監視確認 | 上記の CPU 負荷試験用 Run Command を実行（最大10分間 CPU 負荷） | CPU Metric Alert が発報する | `timeout` による自動終了を待つ |
| Agent 異常確認 | Run Command: `systemctl list-units 'azuremonitor*'` で AMA のサービス名を確認後、`systemctl stop azuremonitoragent`（バージョンにより `azuremonitor-agentlauncher` / `azuremonitor-coreagent` も停止） | Heartbeat 欠損 Alert が発報する | Run Command で停止したサービスを `systemctl start` し、Heartbeat 再到着・Alert 解決を確認 |
| Gateway 監視確認 | Run Command（VM01）: `systemctl stop simple-web` | Unhealthy Host Alert が発報する | Run Command で `systemctl start simple-web`、Backend Health が Healthy に戻ることを確認 |
| Backend 1台停止時の転送確認 | `az vm deallocate -g "$RG" -n <VM01>` 後に `curl http://<appgw_public_ip>/` を複数回実行 | VM02 のホスト名のみ返り、サービスが継続する（VM Availability / Unhealthy Host Alert も発報し得る） | `az vm start -g "$RG" -n <VM01>`、Backend Health が Healthy に戻り VM01 にも振り分けられることを確認 |
| 5xx 監視確認 | Workbook で ResponseStatus / BackendResponseStatus を確認 | 両者が区別して表示される（ResponseStatus = AppGW 経由でクライアントへ返却された 5xx、BackendResponseStatus = Backend が AppGW へ返した 5xx） | - |
| 通知確認 | 上記 Alert 発報時 | Action Group 経由で Email を受信する | - |
| 可視化確認 | Workbook を表示 | VM / Application Gateway / Alert / Log Error が表示される | - |

- Heartbeat 到着確認・Syslog 実ログ到着確認・Error Pattern Alert 発報確認は、それぞれ確認対象の経路が異なるため個別に実施する。
- Log Search Alert は `skip_query_validation = true` で作成するため、KQL がエラーなく実行できること・Alert が意図どおり発報／解決することを実環境で確認する。
- Agent 停止中は AMA 拡張機能の自動アップグレード等によりサービスが再起動される可能性があるため、試験中はサービス状態を確認する。

## 削除手順

検証完了後は継続課金を防ぐため、必ず削除する。

```bash
cd envs/dev
terraform destroy
```

## State / Git 管理方針

- Local State を使用し、`*.tfstate` / `*.tfstate.*` は Git 管理対象外。
- 実値を含む `terraform.tfvars` は Git 管理対象外とし、`terraform.tfvars.example` のみ公開する。
- `.terraform.lock.hcl` は Git 管理対象、`.terraform/` は管理対象外。
- 保存 plan（`dev.tfplan` 等の `*.tfplan`）は機密値を含み得るため Git 管理対象外。
- レビュー作業用を含む ZIP（`*.zip`）は公開対象外のため Git 管理対象外。
- 認証情報・秘密鍵・パスワード等はリポジトリへ保存しない。

## AI 活用方針

- 要件定義・基本設計は開発者が主導し、AI は文書化・検討を支援する。
- Terraform コードは確定した基本設計書を入力として Claude Code で実装し、Codex による独立レビューと開発者レビューを経て修正する。
- 要件・設計・スコープ・レビュー指摘の採否・テスト結果の最終判断は開発者本人が行う。
- 詳細は [AI-Assisted Development & Review Process](docs/AI_ASSISTED_DEVELOPMENT.md) / [AI Code Review Report](docs/reviews/AI_CODE_REVIEW_REPORT.md) を参照。

---

<a id="english"></a>

# aws-to-azure-terraform-migration

A personal development project to migrate an existing AWS infrastructure (an ALB, two EC2 instances, and CloudWatch monitoring) to Microsoft Azure.

| Area | Description |
|---|---|
| Objective | Migrate an existing AWS web infrastructure by redesigning it around Azure's architecture model, rather than reproducing the AWS configuration one-to-one, and make the deployment reproducible with Terraform. |
| Design and implementation | Requirements specification and high-level design documents; a modular Azure Terraform implementation covering Application Gateway, two backend VMs distributed across availability zones, NSGs, NAT Gateway, Azure Monitor, Log Analytics, alerts, and a workbook. |
| Use of AI | A cross-review workflow with Claude Code handling Terraform implementation and Codex providing independent code review. The developer owns requirements, design, scope, decisions on review findings, and final approval. |
| Current status | Static review completed (**GO**). `terraform plan` / `apply` and validation in a live Azure environment are scheduled for a subsequent phase. |

> The existing AWS Terraform source code is not reproduced in this repository for copyright reasons. This repository presents the architecture, migration approach, Azure implementation, and test strategy.

## Public Documentation

| Document | Description |
|---|---|
| [Requirements Specification](docs/requirements/AWS_to_Azure_Migration_Requirements.pdf) | Migration objectives, scope, exclusions, and non-functional requirements |
| [High-Level Design](docs/design/AWS_to_Azure_Migration_Basic_Design.pdf) | Networking, security, monitoring and logging, Terraform structure, and test strategy |
| [AI-Assisted Development & Review Process](docs/AI_ASSISTED_DEVELOPMENT.md) | Responsibilities of AI tools and the developer, and the development and review workflow |
| [AI Code Review Report](docs/reviews/AI_CODE_REVIEW_REPORT.md) | AI review findings, acceptance or rejection decisions, and remediation results |

## Development Process and Responsibilities

```
Requirements definition → High-level design → Terraform implementation by Claude Code → Independent review by Codex
  → Developer assessment of findings and scope → Remediation and re-review → Final Cross Review → Static Review GO
```

| Responsibility | Owner |
|---|---|
| Requirements definition, high-level design, scope decisions, acceptance or rejection of review findings, and final approval | **The developer** |
| Terraform implementation and remediation | Claude Code |
| Independent code review | Codex |

- AI did not autonomously design the project or make project decisions. AI generated review findings, but these were not applied mechanically. The developer evaluated each finding against the requirements, high-level design, Azure specifications, and project scope before deciding whether to accept it (for example, accepting findings while keeping HTTPS, WAF, and Private Endpoint outside the project scope).
- Separate AI tools handled implementation and review, so the implementation was not reviewed by the same AI tool that produced it.
- See [AI-Assisted Development & Review Process](docs/AI_ASSISTED_DEVELOPMENT.md) and [AI Code Review Report](docs/reviews/AI_CODE_REVIEW_REPORT.md) for details.

### Static Review Results

| Item | Result |
|---|---|
| P0 (must be resolved before plan) | 0 |
| P1 (resolution strongly recommended before plan) | 0 |
| `terraform fmt -recursive -check` | Success |
| `terraform validate` | Success |
| Final Verdict | **GO** |

> The static review GO verdict reflects static checks of the code and design; it does not mean that validation in a live Azure environment is complete. `terraform plan` / `apply` and live Azure validation ([Test Procedures](#test-procedures-live-environment-validation)) will be performed in a subsequent phase.

## Architecture Overview

Application Gateway accepts HTTP traffic on port 80 from the internet and forwards it to two Azure VMs in the backend subnet.
The backend VMs have no public IP addresses. Inbound traffic reaches them only through Application Gateway, and outbound traffic uses NAT Gateway.
Azure Monitor, Log Analytics, and an Action Group provide monitoring, logging, and notifications, with visualization through an Azure Monitor Workbook.

```
Internet ──HTTP/80──> Application Gateway (Standard_v2, 10.0.1.0/24)
                              │ HTTP/80
                              ▼
                      Backend Subnet (10.0.3.0/24) ──Outbound──> NAT Gateway ──> Internet / Azure Monitor
                       ├─ VM01 (Zone 1, Ubuntu 24.04, no public IP)
                       └─ VM02 (Zone 2, Ubuntu 24.04, no public IP)

Azure Monitor Agent + DCR (Syslog) ──> Log Analytics ──> Alert ──> Action Group ──> Email
Azure Monitor Workbook (consolidated view of VMs / Application Gateway / alerts / log errors)
```

| Resource | Configuration |
|---|---|
| Region | Japan East |
| VNet | 10.0.0.0/16 |
| Subnets | Dedicated Application Gateway subnet: 10.0.1.0/24; backend subnet: 10.0.3.0/24 |
| Application Gateway | Standard_v2, capacity 1, HTTP listener on port 80, backend pool (VM01 / VM02), HTTP health probe |
| Backend VMs | Two Azure B-series VMs, Ubuntu Server 24.04 LTS, SSH public key authentication only, system-assigned managed identities, Python HTTP server started through cloud-init |
| NSGs | Associated with the Application Gateway subnet and backend subnet, respectively |
| NAT Gateway | Outbound connectivity for the backend subnet |
| Monitoring | Log Analytics, Azure Monitor Agent (AMA) + Data Collection Rule (DCR) for Syslog, metric alerts, log search alerts, Action Group (email), and workbook |

Out of scope: databases (including database subnets and NSGs), HTTPS / certificates, remote backend, CI/CD, WAF, autoscaling, and Private Endpoint.

### Backend NSG (Inbound)

Application traffic to the backend is allowed only when forwarded by Application Gateway.
The default NSG rule `AllowVNetInBound` (65000) would otherwise allow traffic from VNet resources other than Application Gateway, so an explicit deny rule with a higher priority takes precedence.

| Priority | Rule | Description |
|---|---|---|
| 100 | Allow-AppGW-HTTP-Inbound | Allow Application Gateway subnet → backend TCP/80 (forwarded traffic and health probes) |
| 200 | Deny-Internet-HTTP-Inbound | Deny Internet → backend TCP/80 |
| 210 | Deny-Internet-SSH-Inbound | Deny Internet → backend TCP/22 |
| 4000 | Allow-AzureLoadBalancer-Inbound | Allow AzureLoadBalancer traffic (equivalent to the default rule; explicitly allows Azure platform traffic before Deny-VNet) |
| 4096 | Deny-VNet-Inbound | Deny all VirtualNetwork → backend traffic (takes precedence over the default AllowVNetInBound rule) |

Outbound traffic uses the default NSG rules (Azure Monitor access and OS package downloads through NAT Gateway).

### Monitoring Semantics

| Alert / View | Metric / Data | Meaning |
|---|---|---|
| `*-agw-response-5xx-high` | `ResponseStatus` (HttpStatusGroup=5xx) | 5xx responses returned to clients through Application Gateway |
| `*-agw-backend-response-5xx-high` | `BackendResponseStatus` (HttpStatusGroup=5xx) | 5xx responses returned by the backend to Application Gateway |
| `*-agw-unhealthy-hosts` | `UnhealthyHostCount` | Number of backends identified as unhealthy by health probes |
| `*-ama-heartbeat-missing` | Log Analytics `Heartbeat` | Whether AMA is communicating successfully with Azure Monitor |
| `*-log-error-<pattern>` | Log Analytics `Syslog` | Whether a target error pattern has been written to Syslog |

- AMA Heartbeat monitoring confirms that AMA is communicating successfully; it does not guarantee that the entire `journald → rsyslog → AMA → Syslog` collection pipeline is working. Heartbeat can remain healthy even when Syslog data is not arriving because rsyslog has stopped or the DCR is misconfigured. Actual Syslog ingestion must therefore be verified in a separate test.
- Log search alerts (Heartbeat / Error Pattern) use `skip_query_validation = true` to prevent query validation from failing at creation time in a new workspace before data has arrived. KQL correctness and alert firing must therefore be verified in a live Azure environment.

## Directory Structure

```
.
├── docs/
│   ├── requirements/             # Requirements specification (PDF)
│   ├── design/                   # High-level design (PDF)
│   ├── reviews/                  # AI Code Review Report
│   └── AI_ASSISTED_DEVELOPMENT.md
├── envs/
│   └── dev/                      # Root module (environment-specific values centralized in terraform.tfvars)
│       ├── versions.tf
│       ├── providers.tf
│       ├── main.tf
│       ├── variables.tf
│       ├── outputs.tf
│       └── terraform.tfvars.example
└── modules/
    ├── network/                  # Resource group, VNet, subnets, NAT Gateway
    ├── security/                 # NSGs, NSG rules, subnet associations
    ├── compute/                  # NICs, VMs, cloud-init
    ├── application_gateway/      # Public IP, Application Gateway, backend pool associations
    └── monitoring/               # Log Analytics, AMA, DCR, alerts, Action Group, workbook
```

### Key Dependencies Between Modules

Terraform creates independent resources in parallel based on its dependency graph. Modules do not execute in a strictly sequential order. The main dependencies are:

- `network` → `security`: Associate NSGs with subnets.
- `network` → `security` → `compute`: NICs reference the subnet ID after the NAT Gateway and backend NSG associations are established (NAT Gateway / NAT public IP → NAT public IP association → backend subnet NAT association → backend NSG association → NIC → VM).
- `security` → `application_gateway`: Application Gateway references its subnet ID after the NSG is associated, including Azure-required rules such as GatewayManager.
- `compute` → `application_gateway`: Associate VM NICs with the backend pool.
- `compute` / `application_gateway` → `monitoring`: Use VMs / Application Gateway as targets for alerts, AMA, DCRs, and the workbook.

## Prerequisites

- Terraform >= 1.6
- AzureRM Provider ~> 4.0
- Azure CLI (authenticated with `az login`)
- SSH public key

## Deployment Procedure

> `terraform apply` is not performed in the current phase. The following procedure is intended for the subsequent validation phase.

```bash
cd envs/dev

# 1. Create the variable file and populate it with actual values (excluded from Git)
cp terraform.tfvars.example terraform.tfvars

# 2. Authenticate to Azure (set the subscription ID through an environment variable, not in code)
az login
export ARM_SUBSCRIPTION_ID="<subscription-id>"

# 3. Initialize and perform static checks
terraform init
terraform fmt -recursive -check ../..
terraform validate

# 4. Plan and apply (use a saved plan filename matching *.tfplan in .gitignore; do not add it to Git)
terraform plan -out=dev.tfplan
terraform apply dev.tfplan
```

Confirm availability and pricing in Japan East before finalizing `vm_size`, `vm_zones`, and `appgw_zones`, and before running plan.
`vm_zones` must contain no duplicates and must have at least `vm_count` entries so that each VM is placed in a different availability zone. These constraints are checked through validation / preconditions.

## Test Procedures (Live Environment Validation)

### Running Commands Inside VMs

Backend VMs have no public IP addresses, and SSH (TCP/22) from the internet is not allowed. This design remains unchanged.
Tests that require commands inside a VM use **Azure Run Command**.

```bash
RG=$(terraform output -raw resource_group_name)
VM=<value from backend_vm_names (e.g., zhou-3tier-dev-vm-01)>

az vm run-command invoke -g "$RG" -n "$VM" \
  --command-id RunShellScript --scripts "<command to execute>"
```

For the CPU load test, run the following command in Bash after setting `RG` / `VM` as above. Enclose the `--scripts` argument in single quotes so that `$()` is evaluated on the remote VM rather than expanded on the local terminal.

```bash
az vm run-command invoke -g "$RG" -n "$VM" \
  --command-id RunShellScript \
  --scripts 'for i in $(seq $(nproc)); do timeout 600 yes > /dev/null & done; wait'
```

`timeout` automatically stops the CPU load after a maximum of 10 minutes. While the test is running, do not send another Run Command to the same VM; wait for it to finish automatically.

### Test Cases

| Area | Procedure | Expected Result | Recovery |
|---|---|---|---|
| Connectivity | Run `curl http://<appgw_public_ip>/` multiple times | Hostnames from VM01 / VM02 are returned | - |
| Security | Inspect backend NICs and NSGs in the portal / CLI | Backend VMs have no public IP addresses and cannot be accessed directly from the internet | - |
| Heartbeat ingestion | Run `Heartbeat \| where TimeGenerated > ago(15m) \| summarize max(TimeGenerated) by Computer` in Log Analytics | Heartbeats from all backend VMs are present | - |
| Actual Syslog ingestion | Run Command: `logger -t simple-web "syslog arrival test"` → run `Syslog \| where SyslogMessage has "arrival"` in Log Analytics | A Syslog record from the tested VM arrives, confirming the `journald → rsyslog → AMA → Syslog` pipeline | - |
| Error pattern alert firing | Run Command: `logger -t simple-web "error test"` | The `*-log-error-error` alert fires and an email is received | Wait for automatic resolution (auto mitigation) |
| CPU monitoring | Execute the CPU load test Run Command above (CPU load for up to 10 minutes) | The CPU metric alert fires | Wait for `timeout` to stop the load automatically |
| Agent failure | Use Run Command: `systemctl list-units 'azuremonitor*'` to identify AMA service names, then run `systemctl stop azuremonitoragent` (depending on the version, also stop `azuremonitor-agentlauncher` / `azuremonitor-coreagent`) | The missing heartbeat alert fires | Use Run Command to run `systemctl start` for the stopped services; confirm heartbeat ingestion resumes and the alert resolves |
| Gateway monitoring | Run Command (VM01): `systemctl stop simple-web` | The unhealthy host alert fires | Use Run Command to run `systemctl start simple-web`; confirm backend health returns to Healthy |
| Traffic forwarding with one backend stopped | Run `az vm deallocate -g "$RG" -n <VM01>`, then run `curl http://<appgw_public_ip>/` multiple times | Only the VM02 hostname is returned and service continues (VM availability / unhealthy host alerts may also fire) | Run `az vm start -g "$RG" -n <VM01>`; confirm backend health returns to Healthy and traffic is also routed to VM01 again |
| 5xx monitoring | Inspect ResponseStatus / BackendResponseStatus in the workbook | The two are displayed separately (ResponseStatus = 5xx responses returned to clients through Application Gateway; BackendResponseStatus = 5xx responses returned by the backend to Application Gateway) | - |
| Notifications | Trigger the alerts described above | Email is received through the Action Group | - |
| Visualization | Open the workbook | VMs / Application Gateway / alerts / log errors are displayed | - |

- Perform heartbeat ingestion, actual Syslog ingestion, and error pattern alert firing tests separately because each verifies a different path.
- Because log search alerts are created with `skip_query_validation = true`, verify in the live environment that KQL executes without errors and that alerts fire and resolve as intended.
- While the agent is stopped, services may restart because of mechanisms such as automatic upgrades of the AMA extension. Check service status throughout the test.

## Cleanup Procedure

After validation is complete, delete the resources to prevent ongoing charges.

```bash
cd envs/dev
terraform destroy
```

## State and Git Management Policy

- Use local state; exclude `*.tfstate` / `*.tfstate.*` from Git.
- Exclude `terraform.tfvars`, which contains actual values, from Git; publish only `terraform.tfvars.example`.
- Track `.terraform.lock.hcl` in Git; exclude `.terraform/`.
- Exclude saved plans (`*.tfplan`, such as `dev.tfplan`) from Git because they may contain sensitive values.
- Exclude ZIP files (`*.zip`), including review archives, from Git because they are not intended for publication.
- Do not store credentials, private keys, passwords, or other secrets in the repository.

## AI Usage Policy

- The developer leads requirements definition and high-level design; AI assists with documentation and evaluation.
- Claude Code implements the Terraform code using the finalized high-level design document as input. The code is then revised following independent review by Codex and review by the developer.
- The developer makes the final decisions on requirements, design, scope, acceptance or rejection of review findings, and test results.
- See [AI-Assisted Development & Review Process](docs/AI_ASSISTED_DEVELOPMENT.md) / [AI Code Review Report](docs/reviews/AI_CODE_REVIEW_REPORT.md) for details.
