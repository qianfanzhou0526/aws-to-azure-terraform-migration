# 認証情報・Subscription ID はコードに記載しない。
# 実行時に Azure CLI 認証（az login）と環境変数 ARM_SUBSCRIPTION_ID で指定する。
provider "azurerm" {
  features {}
}
