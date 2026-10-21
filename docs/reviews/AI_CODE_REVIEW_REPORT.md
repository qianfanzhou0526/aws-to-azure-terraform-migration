# AI Code Review Report

## 1. 目的

本ドキュメントは、「AWS基盤
Azure移行プロジェクト」におけるTerraform実装のAIコードレビュー結果と、その指摘に対する判断・対応を記録するものである。

本プロジェクトでは、実装担当AIとレビュー担当AIを分離し、レビュー指摘を自動的に採用するのではなく、要件・基本設計・Azure仕様・プロジェクトスコープを踏まえて開発者本人が最終判断を行った。

------------------------------------------------------------------------

## 2. Review方針

-   Implementation: Claude Code
-   Independent Review: Codex
-   Final Cross Review: 実装・修正担当とは異なるAIによる再確認
-   Final Decision: 開発者本人

主な確認観点は以下とした。

-   要件定義・基本設計との整合性
-   Terraform構文・依存関係
-   AzureネットワークおよびNSG設計
-   Application Gateway構成
-   Backend VMの公開範囲
-   NAT GatewayによるOutbound経路
-   Azure Monitor / AMA / DCR / Alert構成
-   READMEに記載した実環境テスト手順
-   公開リポジトリとしての安全性

------------------------------------------------------------------------

## 3. Review Summary

  ----------------------------------------------------------------------------------------------------------------
  Review Phase            Result                  概要
  ----------------------- ----------------------- ----------------------------------------------------------------
  Initial Implementation  Validation Success      `terraform fmt` / `terraform validate` 成功

  Review #1               **NO-GO**               P0を含むネットワーク・依存関係・監視・テスト手順上の指摘を検出

  Correction #1           Completed               指摘内容を確認し、採用項目を修正

  Review #2               **CONDITIONAL GO**      P0解消。設計文言、Syslog確認方針、Run Command等に残課題

  Final Correction        Completed               設計・README・Terraform依存関係等を最終調整

  Final Cross Review      **GO**                  新規P0/P1なし。静的レビュー完了
  ----------------------------------------------------------------------------------------------------------------

**Final Result: P0 = 0 / P1 = 0 / Static Review = GO**

------------------------------------------------------------------------

## 4. 主なReview指摘と対応

  ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
  ID          Severity    Review指摘                                                               人工判断    対応                                                                                   Result
  ----------- ----------- ------------------------------------------------------------------------ ----------- -------------------------------------------------------------------------------------- -----------
  R-01        P0          Backend NSGでAzure既定の `AllowVNetInBound`                              採用        必要なAzureプラットフォーム通信を許可した上で、不要なVNet内Inbound通信を明示的にDeny   Closed
                          により、AppGW以外のVNet内通信が許可される可能性                                                                                                                             

  R-02        P1          NAT GatewayとPublic IP等の依存関係が不十分で、Backend                    採用        resource attribute referenceを利用して依存関係を明確化                                 Closed
                          VM初期化時のOutbound経路確立順序に懸念                                                                                                                                      

  R-03        P1          Application Gateway 5xx監視の設計文言と実際のMetric semanticsが不一致    採用        `ResponseStatus` と `BackendResponseStatus`                                            Closed
                                                                                                               の意味を整理し、コード・README・基本設計を統一                                         

  R-04        P1          AMA HeartbeatだけではSyslogのEnd-to-End収集正常性を保証できない          部分採用    AMA稼働はHeartbeatで監視し、Syslog到着は実環境テストで確認する責務分離を採用           Closed

  R-05        P1          READMEのAzure Run CommandによるCPU負荷試験でShell展開・停止方法に問題    採用        リモート側での式評価を保護し、`timeout` による自動終了方式へ修正                       Closed

  R-06        P2          Backend NIC / VMがBackend NSG関連付け完了を待つ依存関係になっていない    採用        Security moduleの出力を介してComputeへの自然なTerraform依存関係を追加                  Closed

  R-07        P1          Scheduled Query                                                          採用        `skip_query_validation = true` を使用し、不要な待機処理や二段階デプロイは導入しない    Closed
                          Alert作成時の初期Query/Table検証により初回デプロイが不安定になる可能性                                                                                                      

  R-08        P1          Terraform planファイル名と `.gitignore` のパターンが一致していない       採用        READMEのplanファイル名とignoreルールを整合                                             Closed

  R-09        P1          Backend VMにPublic IP/Internet                                           採用        Azure Run Commandを利用するテスト手順へ変更                                            Closed
                          SSHがないため、README記載のVM内テスト方法ではアクセス経路が不足                                                                                                             

  R-10        P2          Review用ZIPのignoreが特定ファイル名のみ                                  採用        `.gitignore` を `*.zip` に変更                                                         Closed
  ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

------------------------------------------------------------------------

## 5. 代表的な判断事例

### 5.1 Backend NSG

初期実装ではApplication
GatewayからBackendへのTCP/80を許可し、InternetからのHTTP/SSHを拒否していた。

しかしAzure
NSGの既定ルールを含めて評価すると、同一VNet内からの不要な通信を十分に制限できていない可能性があった。

この指摘はセキュリティ設計に直接影響するためP0として受け入れ、明示的なルールを追加した。

### 5.2 Syslog監視

レビューでは、AMA
Heartbeatが存在していてもSyslog収集経路全体の正常性を保証できないことが指摘された。この指摘自体は妥当と判断した。

一方、本プロジェクトの規模では「Syslog未着を継続的に検知する追加Alert」まで実装すると監視設計が過剰になると判断した。

そのため以下の方針とした。

-   AMA Agentの稼働状態: Heartbeatで監視
-   Syslog End-to-End収集: 実環境テストでLog Analyticsへの到着を確認
-   Syslog未着の継続Alert: プロジェクト対象外

これはAIの指摘を単純に採用・拒否するのではなく、技術的妥当性とプロジェクトスコープを分けて判断した例である。

### 5.3 Terraform Dependency

レビューを通じ、NAT、Subnet、NSG、NIC、VMの作成順序を確認した。

最終的な主要依存関係は以下の通りである。

``` text
NAT Gateway / NAT Public IP
→ NAT Public IP association
→ Backend Subnet NAT association
→ Backend NSG association
→ Backend NIC
→ Backend VM
```

module全体への広い `depends_on` は追加せず、resource reference / module
outputを利用した自然な依存関係を優先した。

------------------------------------------------------------------------

## 6. Final Cross Review

最終修正後、実装担当・直前修正担当とは異なるAIによるクロスレビューを実施した。

確認結果:

-   新規P0: なし
-   新規P1: なし
-   `terraform fmt -recursive -check`: Success
-   `terraform validate`: Success
-   Terraform dependency graph: 確認済み
-   Backend NSG修正: 確認済み
-   NAT / NSG / NIC / VM dependency: 確認済み
-   Application Gateway 5xx監視の設計整合: 確認済み
-   AMA Heartbeat / Syslog責務分離: 確認済み
-   Azure Run Commandテスト手順: 確認済み
-   `.gitignore` のZIP除外: 確認済み

### Final Verdict

**GO**

静的実装・コードレビュー工程を完了とし、以降の確認事項はAzure実環境テストで検証する。

------------------------------------------------------------------------

## 7. 実環境で確認する事項

Static Reviewでは確認できない以下の項目は、Azure実環境で検証する。

-   Japan EastにおけるVM SKU / Availability Zoneの利用可否
-   Application Gateway Zoneの利用可否
-   Effective NSG Rules
-   NAT Gateway経由のBackend Outbound通信
-   Application Gateway Backend Health / Health Probe
-   Backend VM停止時の振り分け
-   AMA / DCR / SyslogのEnd-to-Endログ到着
-   KQL / Scheduled Query Alertの実動作
-   Metric Alert / Action Group通知
-   Application Gateway Metric semanticsの実データ確認
-   Workbook表示
-   テスト完了後の `terraform destroy`

------------------------------------------------------------------------

## 8. 結論

本レビューでは、AIによるコード生成結果をそのまま完成物とせず、独立したAIレビュー、開発者による指摘内容の評価、修正、再レビューという工程を実施した。

最終的にP0/P1を解消し、Terraformの静的検証および設計整合性確認を完了した。

本プロジェクトにおけるAIは実装・レビューを支援するツールとして利用し、要件、設計、スコープ、指摘の採否および最終承認は開発者本人が担当した。
