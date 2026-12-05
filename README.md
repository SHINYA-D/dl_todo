# dl_todo

API から大量の Todo をダウンロードしてローカル DB（SQLite）に保存する Flutter アプリです。
**ダウンロード時の画面のカクつき（ジャンク）を、Flutter DevTools で計測・比較するための検証用アプリ**として作っています。

- API サーバー（BE）：[dl_todo_be](https://github.com/SHINYA-D/dl_todo_be)
- BE は、長文のメモ（約 2.1 万文字）を持つ Todo を 1000 件返します（レスポンスは約 63 MB）

## できること

| 機能 | 内容 |
|---|---|
| DL | API から Todo を取得して、ローカル DB に保存し、一覧に表示する |
| モード切り替え | DL の処理を、どのスレッド（Isolate）で行うかを切り替える |
| 全削除 | ローカル DB のデータをすべて削除する（サーバーのデータは消えない） |

### モード（DL 処理をどこで行うか）

| モード | 内容 | 画面 |
|---|---|---|
| `main` | 通信・JSON 解析・DB 保存を、すべてメイン Isolate で行う | 処理中に画面が止まる（ジャンクが起きる） |
| `isolate` | 通信・JSON 解析・DB 保存を、まとめて別 Isolate で行う | 処理中も画面が止まらない |

## 構成

```
┌──────────────┐  HTTP   ┌────────────────────┐        ┌──────────────────────┐
│ dl_todo (FE) │ ──────▶ │ dl_todo_be (BE)    │ ─────▶ │ PostgreSQL 16        │
│ Flutter      │  :8080  │ Spring Boot/MyBatis│  :5432 │ （Docker で起動）      │
│ + SQLite     │         │ （PC 上で直接起動） │        │                      │
└──────────────┘         └────────────────────┘        └──────────────────────┘
```

| 項目 | バージョン |
|---|---|
| Flutter | 3.32.0（[FVM](https://fvm.app/) で管理。`.fvmrc` を参照） |
| Dart | 3.8.0 |
| 主なパッケージ | `http`（通信）、`sqflite`（ローカル DB） |

### 対応プラットフォーム

| プラットフォーム | 状態 |
|---|---|
| Android | ✅ 動作確認済み（実機） |
| iOS | ⚠️ 未確認 |
| Web / Windows / Linux | ❌ 非対応（`sqflite` が対応していないため） |
| macOS | ❌ 非対応（通信の許可を設定していないため） |

## 環境構築

### 必要なもの

| もの | 用途 |
|---|---|
| Flutter 3.32.0 | FE のビルド・実行（FVM を使うのがおすすめ） |
| Android Studio | Android SDK とエミュレータ。同梱の JDK も Android ビルドに使われる |
| JDK 17〜23 | Android ビルド（Gradle 8.12）に必要。Android Studio 同梱の JDK で可 |
| Docker | BE が使う DB（PostgreSQL）の起動 |
| JDK 25 | BE の起動 |

> **⚠️ JDK のバージョンに注意**
> BE は JDK 25 が必要ですが、FE の Android ビルドは **JDK 25 では動きません**（Gradle 8.12 が JDK 23 までの対応のため）。
> `flutter run` / `flutter build` は Android Studio 同梱の JDK を優先して使うので、通常は問題ありません。
> もし `Unsupported class file major version` などのエラーが出たら、次のコマンドで Android ビルドに使う JDK を指定してください。
>
> ```sh
> flutter config --jdk-dir="<JDK 17〜23 のパス>"
> ```

### 1. BE（API サーバー）を起動する

詳しくは [dl_todo_be の README](https://github.com/SHINYA-D/dl_todo_be) を参照してください。ここでは流れだけを書きます。

```sh
git clone https://github.com/SHINYA-D/dl_todo_be.git
cd dl_todo_be
cp .env.example .env        # POSTGRES_PASSWORD を自分で決めた値に書き換える
docker compose up -d        # DB を起動（初回は 1000 件のテストデータが自動で作られる）
./mvnw spring-boot:run      # API を起動（http://localhost:8080）
```

別のターミナルで次のコマンドを実行し、`status=200` と表示されれば準備完了です。

```sh
curl -s -o /dev/null -w "status=%{http_code} size=%{size_download}\n" http://localhost:8080/api/todos
```

レスポンスは長文 1000 件（約 63 MB）あるので、`curl http://localhost:8080/api/todos` のようにそのまま表示すると、ターミナルが埋まってしまいます。

### 2. FE（このアプリ）を準備する

```sh
git clone https://github.com/SHINYA-D/dl_todo.git
cd dl_todo
```

**FVM を使う場合（おすすめ）**

```sh
fvm install          # .fvmrc に書かれた Flutter 3.32.0 をインストール
fvm flutter pub get
```

以降のコマンドは、`flutter` を `fvm flutter` に読み替えてください。

**FVM を使わない場合**

Flutter 3.32.0 をインストールしてから、次を実行します。

```sh
flutter pub get
```

### 3. 実行する

API の接続先は、実行する端末によって変わります（[lib/config/api_config.dart](lib/config/api_config.dart)）。

| 実行する端末 | 接続先 | 指定 |
|---|---|---|
| Android エミュレータ | `http://10.0.2.2:8080` | 不要（自動） |
| iOS シミュレータ | `http://localhost:8080` | 不要（自動） |
| 実機 | BE を動かしている PC の IP | **必要** |

#### エミュレータ / シミュレータ

```sh
flutter run
```

#### 実機

実機からは `localhost` に届かないので、BE を動かしている PC の IP アドレスを指定します。

1. PC と実機を **同じ Wi-Fi** に接続する
2. PC の IP アドレスを調べる（macOS の場合）

   ```sh
   ipconfig getifaddr en0
   ```

3. IP アドレスを指定して実行する

   ```sh
   flutter run --dart-define=API_BASE_URL=http://<PC の IP>:8080
   ```

接続できない場合は、PC のファイアウォールが 8080 番ポートへの接続を止めていないか確認してください。

#### VS Code を使う場合

[.vscode/launch.json](.vscode/launch.json) に起動構成を用意しています。「実行とデバッグ」から選んで起動できます。

| 起動構成 | 用途 |
|---|---|
| `dl_todo` | エミュレータ / シミュレータ |
| `dl_todo (実機)` | 実機（Debug） |
| `dl_todo (実機 Profile)` | 実機（Profile）。ジャンクの計測用 |

実機用の構成を使うときは、`YOUR_PC_IP` を PC の IP アドレスに書き換えてください。

## ジャンクの計測方法

1. **Profile モード**で実機に起動する（Debug モードは遅いため、正しく計測できません）

   ```sh
   flutter run --profile --dart-define=API_BASE_URL=http://<PC の IP>:8080
   ```

2. ターミナルに表示される URL から **Flutter DevTools** を開き、**Performance** タブを表示する
   （DevTools は Chrome で開くのがおすすめです。Safari では Timeline Events が表示されないことがあります）
3. アプリでモードを選び、**DL** ボタンを押す
4. **Timeline Events** で、次の目印を検索して処理の時間と場所を確認する

| 目印 | 範囲 | 表示される行 |
|---|---|---|
| `ML_DOWNLOAD` | DL ボタンを押してから、一覧が表示されるまで全体 | 目印の名前の行 |
| `ML_API_FETCH` | API 通信 | 目印の名前の行 |
| `ML_JSON_PARSE` | JSON 解析 | `1.ui` または `DartWorker` |
| `ML_DB_SAVE` | ローカル DB への保存 | 目印の名前の行 |
| `ML_DB_READ` | ローカル DB からの読み込み | 目印の名前の行 |
| `ML_DB_ROW_TO_TODO` | 読み込んだデータの変換 | `1.ui` または `DartWorker` |

- **目印の名前の行**に出るもの（非同期の処理）：処理の開始から終了までの時間を確認できます
- **`1.ui` または `DartWorker`** に出るもの（同期の処理）：どのスレッドで動いたかを確認できます
  - `1.ui` の行 → メイン Isolate（画面を描くスレッド）で動いていて、その間は画面が止まる
  - `DartWorker` の行 → 別 Isolate で動いていて、画面は止まらない

各処理の時間は、ターミナルにも `[DL計測]` として出力されます。

## ディレクトリ構成

```
lib/
├── main.dart                         # エントリーポイント
├── config/api_config.dart            # API の接続先・タイムアウト
├── services/todo_api.dart            # API 通信と JSON 解析
├── db/app_database.dart              # SQLite の初期化
├── repositories/todo_repository.dart # API とローカル DB の橋渡し（main / isolate の切り替え）
├── models/                           # Todo のデータ型
└── pages/todo_list_page.dart         # Todo 一覧画面
```
