# ADgrams の Terraform

顧客自身の Google Cloud に ADgrams を建てるための Terraform。
`apply` を実行するのは、顧客のクラウド管理者がインストーラ経由で (自分の Cloud Shell で) 行うときだけ。Claude も CI も `apply` / `destroy` をしない。確かめるのは `fmt`・`validate`・`tflint`・`terraform test` まで。

## 2 つの形

`app_domain` (ADgrams のドメインそのもの) の有無で形が変わる。

| | 既定 (`app_domain = null`) | 独自ドメイン (`app_domain` あり。例 `adgrams.example.com`・専用に取った `adgrams.jp`) |
|---|---|---|
| 画面と MCP の URL | Frontend と MCP の run.app の URL | `{app_domain}`・`mcp.{app_domain}` |
| Frontend の IAP | Cloud Run に直接付けた IAP (`aud` は `/projects/{番号}/locations/{region}/services/adgrams-frontend`) | ALB の IAP (`aud` は `/projects/{番号}/global/backendServices/{番号}`) |
| `lb` | 作らない (`count = 0`)。出力 `dns_records` は空、`lb_ip_address` は `null` | 作る (住所は `module.lb[0]`)。顧客の DNS に、出力 `dns_records` の A レコード 2 つを足す |
| `mcp_allowed_source_ranges` | 入れられない (`[]` のまま。入れると plan で止まる) | 任意 (既定 `[]` は絞らない) |

`tests/direct.tftest.hcl` は既定の形 (と独自ドメインの形との違い) を、`tests/iap.tftest.hcl` は両方の形を、`tests/staged.tftest.hcl` は独自ドメインの形を確かめる。既定の形の Cloud Run の ingress・IAP・IAM と環境変数は、`tests/cloud_run.tftest.hcl` が確かめる (ルートのテストはモジュールの中のリソースを読めないため)。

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
| `main.tf` | provider・モジュールの呼び出し (依存の向きは `lb → cloud_run` だけ。`lb` は `app_domain` があるときだけ作る) |
| `service_accounts.tf` | `adgrams-{api,mcp,frontend}` のサービスアカウント (鍵は作らない) |
| `iap.tf` | IAP のサービス エージェント (`google_project_service_identity`。どちらの形でも IAP が使う。`lb` と `cloud_run` はこの後に作る) |
| `variables.tf` | 変数と `validation`。`app_domain` は任意 (既定 `null` は ALB を作らない。`iap_accessors` の `domain:` と同じ値は断る)。`mcp_allowed_source_ranges` は任意 (既定 `[]` は送り元で絞らない。1 つ以上なら `app_domain` が要る) |
| `locals.tf` | 形 (`use_lb`)・名前・ホスト・run.app の URL・IAP の `aud`・ラベル (`goog-partner-solution`) |
| `outputs.tf` | URL・サービスアカウント・バケットの名前・顧客の DNS に足す A レコード (`dns_records`) など |
| `.tflint.hcl` | tflint の設定 |
| `modules/` | `project_services`・`network` (`mcp_egress_fqdns.json` を含む)・`firestore`・`kms`・`storage`・`logging`・`artifact_registry`・`cloud_run` (3 つのサービスと API の invoker。既定の形では Frontend の Cloud Run の IAP も)・`lb` (ALB・ロードバランサの認証の証明書・Cloud Armor・IAP。`app_domain` があるときだけ) |

## provider の版を上げるとき

Renovate が `google` と `google-beta` を 1 つの PR で上げる。モジュールの `versions.tf` の範囲も同じ値にそろえる。手で上げるときは、全環境のハッシュを入れ直す。

```bash
cd infrastructure/terraform
terraform init -backend=false -upgrade
terraform providers lock -platform=linux_amd64 -platform=linux_arm64 -platform=darwin_amd64 -platform=darwin_arm64
```

## 最初の構築で気をつけること

 - 独自ドメインの形では、インストーラは、先に `-target='module.lb[0].google_compute_global_address.this' -target=module.artifact_registry` だけを `apply` する (2 つがまだ state に無いときだけ。`tests/staged.tftest.hcl` が、この段に Cloud Run と、固定の IP のほかの LB のリソースが入らないことを確かめる)。出力 `dns_records` の A レコード (`{app_domain}`・`mcp.{app_domain}` → ALB の IP) を顧客の DNS に足し、Artifact Registry にイメージを入れる。この 1 回目の `images` には、配布用レジストリの digest をそのまま渡す (形の検証だけ通ればよい)。A レコードが反映されてから、残りを作る (証明書のロードバランサの認証が通るため)
 - Cloud Run のイメージは、最初の `apply` だけ `images` で決める。その後は `adgrams update` が替え、Terraform は戻さない (`ignore_changes`)

## 入力値の例

`examples/` は、インストーラが入力値のバケットに置く `terraform.tfvars.json` と同じ形 (JSON)。値はすべてダミー (`example.com`・ゼロの digest) で、`tests/staged.tftest.hcl` が plan の検証に、インストーラのテストが入力値の検査に通ることを確かめる (インストーラのテストは、2 つの例をそのまま入力値の検査に渡す)。

| ファイル | 内容 |
|---|---|
| `examples/test.tfvars.json` | テスト用。既定の形 (`app_domain` と `mcp_allowed_source_ranges` なし)。`kms_protection_level` が `SOFTWARE`、`audit_bucket_locked` と `deletion_protection` が `false` (`adgrams uninstall` でプロジェクトごと消せる) |
| `examples/production.tfvars.json` | 本番の形。独自ドメインの形 (`app_domain` が `adgrams.example.com`)。鍵・ロック・削除保護は既定の値 (HSM・ロックなし・保護あり。HSM とロックは顧客と決めてから)。`mcp_allowed_source_ranges` は claude.ai の出口 (`160.79.104.0/21` と `153.61.208.0/20`。[Anthropic の一覧](https://platform.claude.com/docs/en/api/ip-addresses)) と会社の固定の送り元の例 |

例は、値を見比べるためだけに使う。このフォルダに `terraform.tfvars`・`terraform.tfvars.json`・`*.auto.tfvars`・`*.auto.tfvars.json` を置かない。Terraform が自動で読み、入力値のバケットの値を黙って上書きするので、インストーラはそれらがあると止まる。入力値を直す手順は [docs/install/troubleshooting.md](../../docs/install/troubleshooting.md#入力値を直す) にある。
