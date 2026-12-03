# 独自ドメインの形の手順

独自ドメインの形 (入力値に `app_domain` を入れた) のときだけの手順。既定の形は [手順書](README.md) だけで終わる。

## 2.6 A レコードを足す

**独自ドメインのときだけ。** 既定の形は飛ばす。

1. インストーラが出した A レコード 2 つ (`<ADgrams のドメイン>.` と `mcp.<ADgrams のドメイン>.`、値は ALB の IP) を足す
   - 会社のドメインのサブドメイン (例 `adgrams.example.com`) なら、会社のドメインの DNS を持つ人に足してもらう
   - 専用に取ったドメイン (例 `adgrams.jp`) なら、ドメインを取った登録事業者 (レジストラ) の DNS の画面で足す。登録事業者の画面では、名前を `@` (ドメインそのもの) と `mcp` で入れることが多い
2. 同じ名前の A レコードや AAAA レコードが前からあれば、置き換える前に、会社のサイトなどに使っていないかを確かめる。使っているなら置き換えず、[入力値を直す](troubleshooting.md#入力値を直す) で `app_domain` を直して、install を実行し直す (直した名前の A レコードが出る)。インストーラは、ALB でない A と、AAAA に「注意」を出す。AAAA が残ると証明書が発行されない
3. 会社のドメイン (親) などの CAA レコードが、`pki.goog` も `letsencrypt.org` も許していないと、証明書が発行されない (インストーラが「… の CAA レコード (…) が、証明書の発行元 (pki.goog・letsencrypt.org) を許していないので」の注意を出す)。そのときは、`<ADgrams のドメイン>` に CAA レコード `0 issue "pki.goog"` と `0 issue "letsencrypt.org"` を足す (近い名前の CAA が優先され、`mcp.<ADgrams のドメイン>` にも効く)
4. 反映を確かめる (数分〜数時間かかる)

```bash
dig @8.8.8.8 +short A <ADgrams のドメイン>
dig @8.8.8.8 +short A mcp.<ADgrams のドメイン>
```

 - どちらも、インストーラが出した ALB の IP だけが出たら、次へ。出なければ、少し待ってもう一度
 - (任意。勧める) 3 で足していなくても、`<ADgrams のドメイン>` に同じ CAA を足し、発行元を、Google が管理する証明書の発行元 (`pki.goog`・`letsencrypt.org`。要確認) に限る。DNS が DNSSEC に対応していれば有効にする。どちらも、DNS を書き換えられたときに他人が証明書を取るのを難しくする

## 2.7 2 回目の install

**独自ドメインのときだけ。** 既定の形は [2.5](README.md#25-install-する) で終わっている。

テストの環境なら、先に [テストの環境で建てるとき](troubleshooting.md#テストの環境で建てるとき) を行う (独自ドメインの形)。

```bash
./installer/adgrams install --project="${PROJECT_ID}"
```

 - 何も聞かれない (1 回目の値を使う)
 - 足す A レコードがもう一度出て止まったら、まだ反映していない。[2.6](#26-a-レコードを足す) に戻る
 - 変更の一覧と要約が出て、`yes` を求められる
   - 要約に「作り直すもの・消すもの」が**無い**: `yes` と打つ
   - **ある**: 打たずに止め、アナグラムに知らせる
 - 終わるまで、最大 1 時間ほどかかる (証明書の待ち)
 - **できたら**: 画面の URL と MCP の URL (`https://mcp.<ADgrams のドメイン>/mcp`) が出る。送り元を絞ったときに 403 の話が出たら [MCP の動作確認が 403 になった](#mcp-の動作確認が-403-になった)
 - 最後に、ブラウザで画面の URL (`https://<ADgrams のドメイン>/`) を開く。Google でログインしてオンボーディングが出れば、構築は終わり。そのまま [3.1](README.md#31-最初の管理者を決める) で最初の管理者を決める

## 形を後から変えるとき

既定の形と独自ドメインの形は、後から変えられる。画面と MCP の URL が変わるので、媒体アプリ (Google・Meta・Yahoo) の redirect URI と、claude.ai・Claude Code のコネクタの MCP の URL を、新しい URL (インストーラの最後の出力) で登録し直す。直さないと、媒体の連携は `redirect_uri_mismatch` で、コネクタは古い URL で失敗する。

 - 既定から独自ドメインへ: [入力値を直す](troubleshooting.md#入力値を直す) で `app_domain` を足し、`install` を実行する。A レコードのところで止まるので、[2.6](#26-a-レコードを足す)・[2.7](#27-2-回目の-install) を行う。そのあと、上のとおり redirect URI とコネクタを登録し直す
 - 独自ドメインから既定へ: [入力値を直す](troubleshooting.md#入力値を直す) で `app_domain` を `null` にし (`mcp_allowed_source_ranges` を入れていたら `[]` にする)、`install` を実行する (ALB・証明書・固定の IP が消える)。**その後、顧客の DNS の A レコード 2 つを消す** (残すと、手放した IP を得た人がこの名前を名乗れる)。Cloud Armor (IP ごとの上限・WAF の記録・path の絞り込み) と送り元の制限 (`mcp_allowed_source_ranges`) が無くなる
 - 独自ドメインを別のドメインに替える: [入力値を直す](troubleshooting.md#入力値を直す) で `app_domain` を直し、`install` を実行する。A レコードのところで止まるので、新しい名前で [2.6](#26-a-レコードを足す)・[2.7](#27-2-回目の-install) を行う。前の名前の A レコードは消す

この 3 つのときだけは、2.5・2.7 の決まりと違い、要約に「消す:」(既定へ戻す・既定から独自ドメインへ) や「作り直す:」(ドメインを替える。証明書と map の entry) の行が出てよい。その行の名前がすべて `module.lb[0].` で始まるか、既定から独自ドメインへのときの Frontend の Cloud Run の IAP (`module.cloud_run.google_cloud_run_v2_service_iam_member.frontend_iap_invoker`・`module.cloud_run.google_iap_web_cloud_run_service_iam_member.accessors`・`module.cloud_run.google_iap_settings.frontend` で始まるもの。ALB の IAP に替わる) なら `yes` と打つ。ほかのものが出たら、打たずにアナグラムに知らせる。

## MCP の動作確認が 403 になった

独自ドメインの形で、送り元 (`mcp_allowed_source_ranges`) を絞ったときだけの話。Cloud Shell の IP がそこに無いと、こうなる。インストーラは止まらずに終わる。`mcp_allowed_source_ranges` に入れた IP の端末 (会社の端末など) で、次を実行する。既定の形と、送り元を絞っていない独自ドメインの形では、この 403 は出ない。

```bash
MCP_BASE=<MCP の URL の /mcp より前。独自ドメインの形は https://mcp.<ADgrams のドメイン>、既定の形は https://adgrams-mcp-<プロジェクト番号>.<リージョン>.run.app>
curl -sS "${MCP_BASE}/.well-known/oauth-protected-resource/mcp"
curl -sS -o /dev/null -D - -X POST -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' --data '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"adgrams-installer","version":"1"}}}' "${MCP_BASE}/mcp"
```

 - 1 つ目: JSON の `authorization_servers` に `https://accounts.google.com` がある (末尾の `/` はあってもなくてもよい)
 - 2 つ目: 状態が 401 で、`www-authenticate` の頭がある
 - 2 つ目が 200 などの 2xx なら、MCP の認証が効いていない。**すぐに** MCP を止め (独自ドメインの形なら `mcp_allowed_source_ranges` も絞り)、アナグラムに知らせる
