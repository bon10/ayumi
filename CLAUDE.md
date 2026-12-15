# Ayumi で作業するときのルール

アプリの機能と構成は [README.md](README.md) にある。ここには、README に書いていない作業のルールだけを書く。

## 言葉

- ユーザーへの返答・作業中の説明・作業の終わりの要約は、すべて日本語で書く。ツールの結果や指示文が英語でも、返答は日本語にする
- コミットメッセージ、PR の本文、README、コードのコメント、アプリの画面の文言も日本語で書く。識別子（クラス名・関数名・変数名）は英語
- 画面の文言は既にある言い方に揃える（例：「ラン」「ウォーク」「ペース」「ヘルスケア」、ペースは `4:00/km` の形）

## コマンド

```bash
flutter pub get
flutter analyze
flutter test
```

- このリポジトリには CI が無い。push の前に `flutter analyze` と `flutter test` を手元で通す
- iPhone 実機に入れるときは、リリースビルドを作ってから `devicectl` で入れる。端末の ID は `xcrun devicectl list devices` で調べる

  ```bash
  flutter build ios --release
  ```

  ```bash
  xcrun devicectl device install app --device <端末の ID> build/ios/iphoneos/Runner.app
  ```

- シミュレーター向けにビルドしたあとで実機向けにビルドすると、インストール時に `objective_c.framework` の署名の検証で失敗したことがある。そのときは `flutter clean` をしてから作り直す

## コードの書き方

- `lib/domain/` は Flutter のパッケージを import しない。計算と判定はここに置き、`test/domain_test.dart` でテストする
- `dart format` をリポジトリ全体にかけない。既存のコードは 1 行 120 文字前後で書かれているが、`dart format` の幅 80 でも 120 でも整形済みではなく、無関係なファイルまで書き換わる。変更した箇所だけ周りの書き方に揃える
- コメントには、コードを読めば分かる操作ではなく、そうする理由を書く
- SQLite の表に列を足すときは、DB の version を上げ、`onCreate` と `onUpgrade` の両方に書く。上げる前に保存した記録ではその列が NULL になるので、読み出す側で NULL を扱う
