# インストーラがすること

`./installer/adgrams` の install と update が、順に行うこと。

1 回目の install:

1. 事前チェック: 入力値の形・リージョン・課金・権限 (`testIamPermissions`)・組織ポリシー (読む前に `orgpolicy.googleapis.com` を有効にする)。直すものをすべて並べて止まる
2. 版の確かめ: 配布物の版を、入力値のバケットの `deployed-release.json` (最後に install・update した版の記録) と比べ、同じ版のときだけ進む。記録が無いときは Cloud Run のサービスを読み、無ければ新しく建て、この配布物のイメージで動いていれば続きとして進み、別のイメージなら止まる
3. 土台: API を有効にし、`<プロジェクト ID>-adgrams-tfstate` と `<プロジェクト ID>-adgrams-inputs` のバケット、サービスアカウント `adgrams-deployer` (Terraform を実行する。今は `roles/owner`。要確認) と `adgrams-updater` (イメージを替える。`roles/run.developer`) を作る。実行した人に `adgrams-deployer` のなりすまし (`roles/iam.serviceAccountTokenCreator`) を付け、通るまで最大 10 分ほど待つ
4. 入力値を `terraform.tfvars.json` にして、入力値のバケットに置く (土台の後。2 回目からはここから読む。秘密は入れない)
5. ドメインを入れたときは、ALB の固定の IP と Artifact Registry だけを作り (`terraform apply -target`)、顧客の DNS に足す A レコード 2 つを出して止まる。入れないときは、Artifact Registry だけを作り、止まらずに 2 回目の内容へ続く

2 回目の install (既定の形は、1 回目の続きとして同じ実行で行う):

1. (独自ドメインのときだけ) 2 つの名前の A レコードが ALB の IP を指すことを `8.8.8.8` に聞いて確かめる。ALB でない A・AAAA・証明書の発行元を許さない CAA があれば注意を出す
2. 3 つのイメージの署名を確かめ、digest のまま `<リージョン>-docker.pkg.dev/<プロジェクト ID>/adgrams` に複製し、複製した先でも確かめる。署名ごと先にあるものは飛ばす
3. `adgrams-deployer` として plan を出し (変わる値もそのまま出る)、要約の後に `yes` と打ったときだけ apply する
4. `adgrams-updater` に、実行用のサービスアカウントの `roles/iam.serviceAccountUser` と、レジストリへの書き込みを付ける
5. 配布物の `release.json` を `deployed-release.json` に置く
6. 動作確認: (独自ドメインのときだけ証明書 (ロードバランサの認証。A レコードが ALB を指してから発行される) を待ち、)Terraform の出力 `app_url`・`mcp_url` の URL で、MCP の Protected Resource Metadata が `https://accounts.google.com` を返すことと、トークンの無い `/mcp` が 401 を返すことを確かめる。終わりに、画面の URL と MCP の URL を出す

update:

1. 実行した人に、`adgrams-deployer` と `adgrams-updater` のなりすましを付ける
2. 新しい版のイメージを確かめて複製する
3. plan を出し、差分があれば `yes` と打ったときだけ apply する
4. `adgrams-updater` として、3 つのサービスを api・mcp・frontend の順に、新しい版のイメージ (digest) に替える
5. `deployed-release.json` をこの版にして、動作確認をする

 - 版を指定する引数は無い。実行した配布物の版 (`release.json`) にする
 - 記録より古い版のときと、記録が無いときは、替える先の版を打たせる (端末で実行したときだけ)
 - 4 で止まったら、3 つの今の版を Cloud Run から読んで出す。1〜3 で止まったら、サービスは前の版のまま
 - まだ無いもの: 今の版から直接上げられるかの確かめと、データの移行のジョブ
