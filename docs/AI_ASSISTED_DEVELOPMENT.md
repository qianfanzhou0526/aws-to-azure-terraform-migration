# AI-Assisted Development & Review Process

## 1. 目的

本ドキュメントは、「AWS基盤
Azure移行プロジェクト」におけるAI支援開発およびコードレビューの進め方を記録するものである。

本プロジェクトでは、生成AIに実装を一任するのではなく、要件・設計・実装・レビューの役割を分離し、異なるAIによるクロスレビューと人間による最終判断を組み合わせる方針を採用した。

> AIの出力をそのまま採用せず、異なるAIによる独立レビューと人間による最終判断を行う。

## 2. 役割分担

  ----------------------------------------------------------------------------------------------------------------------------------
  役割                    担当                    主な責務
  ----------------------- ----------------------- ----------------------------------------------------------------------------------
  Owner / Final Decision  開発者本人              要件整理、基本設計、スコープ決定、レビュー指摘の採否判断、最終承認

  Implementation          Claude Code             基本設計および既存AWS環境を参照したAzure Terraformコードの実装・修正

  Independent Review      Codex                   Terraformコードの独立レビュー、依存関係・Azure仕様・セキュリティ・監視設計の確認

  Architecture / Decision ChatGPT                 設計支援、レビュー結果の整理、技術的妥当性の検討、修正方針の策定支援
  Support                                         
  ----------------------------------------------------------------------------------------------------------------------------------

AWS側のTerraformコードはAs-Is確認用の参照資料としてのみ利用し、Azure側へ機械的に1:1変換しない方針とした。また、権利・公開範囲を考慮し、AWS側のTerraformソースコードは公開リポジトリへ含めていない。

## 3. 開発・レビューの流れ

1.  要件定義・基本設計を作成
2.  Claude Codeが基本設計を基にAzure Terraformを実装
3.  `terraform fmt` / `terraform validate` による静的確認
4.  Codexによる第1回独立レビュー
5.  レビュー指摘を人間が確認し、採用・非採用・スコープ判断を実施
6.  Claude Codeによる修正
7.  Codexによる第2回レビュー
8.  監視範囲などの設計判断を人間が確定
9.  軽微な最終修正
10. 異なるAIによる最終クロスレビュー
11. P0 / P1がないことを確認し、Static ReviewをGOと判定

### Review Result

  -----------------------------------------------------------------------
  Phase                               Result
  ----------------------------------- -----------------------------------
  Initial implementation              `terraform fmt` /
                                      `terraform validate` Success

  Codex Review #1                     **NO-GO**

  Correction                          Review findingsを基に修正

  Codex Review #2                     **CONDITIONAL GO**

  Final correction / design alignment 完了

  Final cross-review                  **GO**

  Final severity                      **P0: 0 / P1: 0**
  -----------------------------------------------------------------------

## 4. 主なレビュー改善例

### 4.1 Backend NSGとAllowVNetInBound

初期実装では、Application Gateway SubnetからBackend
VMへのTCP/80を許可し、InternetからのHTTP/SSHを拒否していた。

独立レビューにより、Azure NSGの既定ルール `AllowVNetInBound`
によって、同一VNet内の別リソースからBackendへ不要な通信が成立する可能性が指摘された。

対応として、Application
Gatewayからの必要な通信を維持しつつ、不要なVNet内Inbound通信を明示的に拒否するルールを追加した。Azure固有のプラットフォーム通信についても確認し、必要なルールとの優先順位を整理した。

### 4.2 NAT Gatewayの依存関係

Backend VMはPublic IPを持たず、Outbound通信にはNAT Gatewayを利用する。

レビューでは、VM初期化時にNAT GatewayとPublic
IPの関連付けが完了していない可能性が指摘された。

Terraformのresource attribute
referenceを利用し、主要な依存関係を以下の順序に整理した。

``` text
NAT Gateway / NAT Public IP
→ NAT Public IP association
→ Backend Subnet NAT association
→ Backend NSG association
→ Backend NIC
→ Backend VM
```

module全体への広い `depends_on`
は避け、可能な範囲でTerraformの自然な依存関係を利用した。

### 4.3 Application Gateway 5xx監視の意味整理

当初の設計文言では「Application Gateway自身の5xx」としていたが、使用する
`ResponseStatus` の意味と完全には一致していなかった。

レビュー後、監視対象を以下のように明確化した。

-   `ResponseStatus`: Application
    Gatewayを経由してクライアントへ返却された5xx
-   `BackendResponseStatus`: BackendからApplication
    Gatewayへ返却された5xx

Terraformコード、Alert、Workbook、README、基本設計書の表現を統一した。

### 4.4 AMA HeartbeatとSyslog収集状態

Azure Monitor
AgentのHeartbeatが正常でも、`journald → rsyslog → AMA → Log Analytics`
のログ収集経路全体が正常とは限らない。

そのため、AMA稼働状態はHeartbeatで監視し、Syslog収集状態は実環境テストでログ到着を確認し、Error
Pattern Alertはテストログを発生させて発報を確認する方針とした。

Syslog未着を継続的に検知するAlertは、本プロジェクトの対象外とした。

### 4.5 Azure Run Commandによる障害試験

Backend VMにはPublic
IPを付与せず、InternetからのSSHも許可しない設計である。

そのため、実環境の障害試験ではAzure Run Commandを利用する方針とした。

レビューによりCPU負荷試験のShell展開と途中停止手順に問題が見つかったため、リモートVM側で評価すべき式を適切に保護し、`timeout`
による自動終了方式へ修正した。

## 5. AI利用時の判断原則

本プロジェクトでは、AIの提案を自動的に採用しない。

レビュー指摘について、要件・基本設計との整合性、Azure上での技術的妥当性、セキュリティへの影響、Terraformの依存関係、プロジェクト規模に対して過剰設計にならないか、実環境テストで確認すべき事項か、公開ポートフォリオとして説明可能か、という観点から人間が最終判断を行った。

例えば、Syslog未着を継続監視する追加Alertについては技術的な意義を認めつつ、本プロジェクトでは実環境受入テストによる確認を採用し、追加実装はスコープ外と判断した。

## 6. Static Review完了時点

最終クロスレビューでは以下を確認した。

-   P0: **0**
-   P1: **0**
-   `terraform fmt -recursive -check`: **Success**
-   `terraform validate`: **Success**
-   Terraform dependency graph: 確認済み
-   基本設計とTerraform実装の主要な整合性: 確認済み
-   Static Review: **GO**

このGOはAzure実環境での動作保証を意味するものではない。実環境でのみ確認可能な項目は、後続の検証工程で確認する。

## 7. 今後の実環境検証

Azure実環境では、主に以下を確認する予定である。

-   Japan EastにおけるVM SKU / Availability Zone / Application Gateway
    Zoneの利用可否
-   `terraform plan` の差分確認
-   NAT Gateway経由のOutbound通信
-   Application GatewayのBackend転送およびHealth Probe
-   NSGによる実効アクセス制御
-   AMA / DCR / Log AnalyticsへのHeartbeat・Syslog到着
-   Metric Alert / Log Alert / Action Group通知
-   Workbook表示
-   Backend VM障害時の振り分け
-   テスト完了後の `terraform destroy`

## 8. 補足

本リポジトリでは、著作権・公開範囲を考慮し、移行元AWS環境のTerraformソースコードを公開しない。

公開対象は、Azure側のTerraform実装、移行方針、設計上の判断、テスト結果、およびAI支援開発・レビューのプロセスを中心とする。
