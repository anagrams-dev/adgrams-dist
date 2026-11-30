# ADgrams の Terraform

顧客自身の Google Cloud に ADgrams を建てるための Terraform。設計は [docs/design/infrastructure.md](../../docs/design/infrastructure.md)。
`apply` を実行するのは、顧客のクラウド管理者がインストーラ経由で (自分の Cloud Shell で) 行うときだけ。Claude も CI も `apply` / `destroy` をしない。確かめるのは `fmt`・`validate`・`tflint`・`terraform test` まで。

## 確かめ方

```bash
task terraform:check
```

次を順に流す。

1. `terraform fmt -check -recursive`
2. `terraform init -backend=false` (state のバケットに触れず、provider だけ取得する)
3. `terraform validate`
4. `terraform test` (`tests/`。`mock_provider` の plan だけで、認証は要らない)
5. `tflint --init && tflint --recursive --config "$(pwd)/.tflint.hcl"` (`.tflint.hcl` の `terraform` と `google` の plugin。`google` の plugin は GitHub から取得する)

lefthook の pre-commit は、tflint を除く 1〜4 だけの `task terraform:validate` を流す。`google` の plugin を GitHub から取れないところ (Claude Code on the web) でもコミットできるようにするため。5 は CI (`.github/workflows/terraform.yml`) が流す。

## ファイル

| ファイル | 内容 |
|---|---|
| `versions.tf` | Terraform `>= 1.17` と provider `google`・`google-beta` の範囲 (`google-beta` は `google` に無いリソースだけ。今は IAP のサービス エージェント)。版は `.terraform.lock.hcl` が固定する |
| `backend.tf` | `backend "gcs" {}` (空)。バケットは `terraform init -backend-config=...` で渡す |
| `main.tf` | provider・モジュールの呼び出し (依存の向きは `lb → cloud_run`・`lb → dns` だけ) |
| `service_accounts.tf` | `adgrams-{api,mcp,frontend}` のサービスアカウント (鍵は作らない) |
| `variables.tf` | 変数と `validation`。`mcp_allowed_source_ranges` は既定なしの必須 |
| `locals.tf` | 名前・ホスト・URL・ラベル (`goog-partner-solution`) |
| `outputs.tf` | URL・サービスアカウント・バケットの名前など |
| `.tflint.hcl` | tflint の設定 |
| `modules/` | `project_services`・`network` (`mcp_egress_fqdns.json` を含む)・`firestore`・`kms`・`storage`・`logging`・`artifact_registry`・`cloud_run` (3 つのサービスと API の invoker)・`lb` (ALB・証明書・Cloud Armor・IAP とそのサービス エージェント)・`dns` (ゾーン・DNSSEC・A・証明書の CNAME・CAA) |

## provider の版を上げるとき

Renovate が `google` と `google-beta` を 1 つの PR で上げる。モジュールの `versions.tf` の範囲も同じ値にそろえる。手で上げるときは、全環境のハッシュを入れ直す。

```bash
cd infrastructure/terraform
terraform init -backend=false -upgrade
terraform providers lock -platform=linux_amd64 -platform=linux_arm64 -platform=darwin_amd64 -platform=darwin_arm64
```

## 最初の構築で気をつけること

 - インストーラは、先に `-target=module.dns.google_dns_managed_zone.this -target=module.artifact_registry` だけを `apply` する (2 つがまだ state に無いときだけ。`tests/staged.tftest.hcl` が、この段に Cloud Run・LB が入らないことを確かめる)。ゾーンの出力 `dns_name_servers` を顧客の DNS に足し、Artifact Registry にイメージを入れる。この 1 回目の `images` には、配布用レジストリの digest をそのまま渡す (形の検証だけ通ればよい)。委任が反映されてから、残りを作る (証明書の DNS 認証が通るため)
 - Cloud Run のイメージは、最初の `apply` だけ `images` で決める。その後は `adgrams update` が替え、Terraform は戻さない (`ignore_changes`)

## 入力値の例

`examples/` は、インストーラが入力値のバケットに置く `terraform.tfvars.json` と同じ形 (JSON)。値はすべてダミー (`example.com`・ゼロの digest) で、`tests/staged.tftest.hcl` が plan の検証に通ることを、インストーラのテストが入力値の検査に通ることを確かめる。

| ファイル | 内容 |
|---|---|
| `examples/test.tfvars.json` | テスト用。`kms_protection_level` が `SOFTWARE`、`audit_bucket_locked` と `deletion_protection` が `false` (`adgrams uninstall` でプロジェクトごと消せる) |
| `examples/production.tfvars.json` | 本番の形。鍵・ロック・削除保護は既定の値 (HSM・ロックなし・保護あり。HSM とロックは顧客と決めてから)。`mcp_allowed_source_ranges` は claude.ai の出口 (`160.79.104.0/21` と `153.61.208.0/20`。[Anthropic の一覧](https://platform.claude.com/docs/en/api/ip-addresses)) と会社の固定の送り元の例 |

例は、値を見比べるためだけに使う。このフォルダに `terraform.tfvars`・`terraform.tfvars.json`・`*.auto.tfvars`・`*.auto.tfvars.json` を置かない。Terraform が自動で読み、入力値のバケットの値を黙って上書きするので、インストーラはそれらがあると止まる。入力値を直す手順は [docs/install/README.md](../../docs/install/README.md#入力値を直す) にある。
