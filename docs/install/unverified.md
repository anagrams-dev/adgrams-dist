# 要確認

本物の Google Cloud と GitHub で、まだ確かめていないこと。最初の導入 (アナグラムの環境) で確かめ、結果をこの文書とインストーラに戻す。

インストーラ (顧客の側):

 - `cosign save` と `cosign load` で、署名ごと Artifact Registry に複製でき、複製した先で `cosign verify` が通るか
 - Artifact Registry が OCI の referrers API に応じるか。応じないと署名は `sha256-<hex>` の tag に置かれ、tag の上書きの禁止 (immutable tags) と、やり直しのときにぶつからないか
 - 事前チェックの権限の名前 (13 個) が、`testIamPermissions` にすべて受け付けられるか (違う名前があると、HTTP 400 で「確かめられませんでした」になる)
 - 組織ポリシーの `--effective` の答えの形 (`spec.rules`)
 - 事前チェックが `orgpolicy.googleapis.com` を有効にした直後に、組織ポリシーを読めるか (読めなければ、注意を出して進む)
 - Cloud Run の `describe` の答えの形 (v1 の `spec.template.spec.containers[0].image`・`status.latestCreatedRevisionName`、リビジョンの `spec.containers[0].image`) と、サービスが無いときの文 (`Cannot find service [<名前>]`)。install の版の確かめ・update の途中の失敗の報告・diagnose が読む
 - 最初の権限の付与から、なりすましが通るまでの時間 (待つのは 10 分)
 - `gcloud storage buckets create` と `update` が、値の無い `--public-access-prevention` を受けるか
 - Cloud Shell で、gcloud のアカウントと Terraform の既定の認証情報が同じ人になるか
 - ロックした監査ログのバケットがあるとき、プロジェクトの削除がどうなるか
 - コネクタ用のクライアントのリダイレクト URI と、Claude Code のコマンドの形
 - 新しい版で provider が上がった後に、前の版の配布物で戻せるか (前の版の Terraform が state を読めずに止まるかもしれない)
 - `asia-northeast2` (大阪) で、使う機能 (FQDN ルール・HSM の鍵など) がすべて使えるか
 - apply の途中で Cloud Shell が切れて残った state のロックを、[state のロックを外す](troubleshooting.md#state-のロックを外す) の `force-unlock` で、本物の Cloud Storage の backend から外せるか
 - `adgrams-deployer` に要るロール (本物の plan から並べ、`roles/owner` から絞る)
 - Google Auth Platform の画面の名前と流れ ([2.4](README.md#24-oauth-クライアントを作る))
 - 既定の形で、`adgrams update` が `adgrams-updater` (`roles/run.developer`) として、IAP を付けた Frontend のイメージを `gcloud run services update --image` で替えられるか

リリース (アナグラムの側。アナグラムの配布の手順書に書く):

 - GitHub Actions から、Workload Identity でリリース用のサービスアカウントになれるか
 - cosign の `gcpkms://` での署名が、リリース用のサービスアカウントの権限 (署名・公開鍵の読み取り・鍵の参照) で通るか
 - `gcloud kms asymmetric-sign` と `get-public-key` が、本物の認証で通るか
 - Artifact Registry への push と digest の受け取り、tag の上書きの禁止の下での cosign の署名の置き場所
 - 本物の token で、配布用リポジトリへの push と Release の作成が通るか
 - 組織の外の顧客の主体に、配布用レジストリの読み取りを付けられるか (アナグラムの組織のドメイン制限付き共有)
