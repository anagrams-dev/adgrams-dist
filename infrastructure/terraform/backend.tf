# state は顧客の Google Cloud の Cloud Storage に置く。バケット名は秘密ではないが顧客ごとに違うため、ここには書かない。
# terraform init -backend-config="bucket=<state のバケット>" -backend-config="prefix=adgrams" のように渡す
terraform {
  backend "gcs" {}
}
