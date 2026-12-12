# AIR HOCKEY PRO（iPad 版）

Android 版（`app/src/main`）を SwiftUI + UIKit で iPad 向けに作り直した Xcode プロジェクトです。

## 開き方
1. このフォルダ（`iOS/`）を Mac にコピー
2. `AirHockeyPro.xcodeproj` を Xcode 16 以降で開く
3. TARGETS > AirHockeyPro > Signing & Capabilities で Team を選び、
   Bundle Identifier（`com.example.airhockeypro`）を自分のものに変更
4. iPad（実機またはシミュレータ）を選んで Run

対応: iPadOS 17 以降 / iPad 専用 / 縦画面固定

## 構成
| ファイル | Android 版での対応 |
| --- | --- |
| `App/ContentView.swift` | 画面遷移（Intent） |
| `Screens/TitleView.swift` | タイトル画面（起動したときだけ。iOS 版で追加） |
| `Screens/MenuView.swift` | MainActivity |
| `Game/GameScreen.swift` | GameActivity・ポーズダイアログ |
| `Game/GameTableView.swift` | 対戦画面の背景・台・ゴール（コードで描画） |
| `Game/GameHUD.swift` | 得点（7 セグメント表示）・名前・中断ボタン |
| `Game/GameView.swift` | GameView（マレット・パックの描画・マルチタッチ） |
| `Game/GameEngine.swift` | GameView（移動・当たり判定・ゴール判定） |
| `Game/CPUPlayer.swift` | CPU 対戦の思考（Android 版にはない新機能） |
| `Screens/ResultView.swift` | ResultActivity |
| `Screens/HistoryView.swift` | HistoryActivity / HistoryAdapter |
| `Screens/ScreenParts.swift` | 初期・結果・履歴画面で共通の部品（背景・斜めの帯・名前の欄・ボタンなど） |
| `Screens/RulePicker.swift` | 初期画面のルールのカードと、開いて選ぶパネル |
| `Screens/MatchIntroView.swift` | START と対戦画面の間の対戦カード（2 秒。iOS 版で追加） |
| `Common/HistoryStore.swift` | HistoryManager（UserDefaults に直近 5 試合） |
| `Common/SoundPlayer.swift` | SoundPool（ボタン・スタート・延長戦・時間切れ・結果画面の音は iOS 版で追加） |

画面はすべて画像を使わずコードで描いています。デザインカンプと同じ 900×1300 の「盤面座標」で
計算・描画し、縦横比を保ったまま画面に収まるよう拡大縮小します（余白には背景の文字柄が広がる）。
速さや大きさは Android 版の値にフィールドの大きさの比（`Board.unit`）を掛けて使っています。
初期・結果・履歴画面は、背景と配置は対戦画面とは別の新しいもの（暗い地に赤と青の斜めの帯）で、
部品のデザイン（名前の欄のストライプ、黒いカプセルに白い枠の選択肢、黒い縁の赤・青、7 セグの数字、丸いボタン、
Teko の文字）を対戦画面にそろえています。
日本語の文字（名前・選択肢・説明）は Murecho（`Resources/Fonts/Murecho-Variable.ttf`。Google Fonts・SIL Open Font License）で表示します。
同じ大きさだと Teko の英数字のほうが 3 割ほど小さく見えるので、英数字と混ざる文字（名前など）では日本語を
Teko の 0.83 倍にし（`AppFont.japaneseScale`）、名前の文字そのものは少し大きくして、英数字と日本語の大きさをそろえています。
効果音は Android 版の mp3 に加えて、iOS 版で次の音を足しています。

| ファイル | 鳴る場面 |
|---|---|
| `button_sound.mp3` | ボタンを押し込んだ瞬間（ButtonStyle の中で鳴らす）。OtoLogic の素材（CC BY 4.0） |
| `intro_sound.wav` | 対戦カード（2 秒）。帯の「シュッ」→ VS の重低音 → 駆け上がって、対戦画面に切り替わる瞬間に切れる |
| `overtime_sound.wav` | 時間切れで同点 → OVERTIME。不安な和音と心臓の音で「次の 1 点」の緊迫感 |
| `timeup_sound.wav` | 時間切れで決着 → TIME UP（やや高めのブザーで「ぷっ・ぷー」） |
| `title_hit_sound.wav` | タイトル画面でロゴが叩きつけられる（重低音と明るい和音） |
| `whoosh_sound.wav` | 帯が差し込む・飛び去る（タイトル画面、結果画面で勝った側の帯） |
| `win_sound.wav` | 結果画面で WIN が飛び出す |
| `score_pop_sound.wav` | 結果画面で得点が出る |

wav の 7 つはプログラムで合成した音です（`Tools/make_sounds.py`。Python と numpy で `python Tools/make_sounds.py AirHockeyPro/Resources/Sounds` を実行すると作り直せます）。ボタンの音は OtoLogic（https://otologic.jp）の素材で、クリエイティブ・コモンズ 表示 4.0 のため、アプリのどこか（設定や説明の画面、App Store の説明など）に「効果音：OtoLogic」のようなクレジットを表示してください。
日本語は同じベースラインだと下がって見えるので、文字の大きさの 0.07 倍だけ持ち上げ（`AppFont.japaneseRise`）、
持ち上げた日本語も含めた文字全体が欄の上下中央に来るように置いています。

- 初期画面：題名の下で 2 人対戦 / CPU 対戦を切り替えます。赤い帯（プレイヤー1。CPU 対戦では CPU の強さを選ぶ）が左から、
  青い帯（プレイヤー2）が右から斜めに差し込み、帯の中の名前の欄に名前を入れます。帯は画面の端まであるので欄が広く、
  長い名前は 2 行に折り返します（20 文字まで）。その下のルールのカードは、いまのルールを 7 セグの値・見出し・図・一文で説明し、
  押すとパネルが開いて先取（5・7・10）か時間制（0:30・1:00・1:30）、DEUCE を選べます。START で開始、右上の丸いボタンで履歴。
- 結果画面：勝った側の大きな帯に WIN と名前、その下に得点、負けた側は細く暗い帯に LOSE と名前、下に MENU。
- 履歴画面：直近 5 試合を新しい順に、赤と青のカプセルに名前と得点（7 セグ）で並べます（勝った側に WIN）。

## 操作
Android 版と同じく、各プレイヤーは自陣で **2 本指** を置いてマレットを操作します
（2 本指の中点に移動、指の間隔でマレットの大きさが変わる）。
1 本指でも動かしたい場合は `GameEngine.requiresTwoFingers` を `false` にしてください。

## CPU 対戦
初期画面で「CPU対戦」を選ぶと、上側（赤）を CPU が操作し、人は下側（青）で遊びます。
強さは「かんたん／ふつう／むずかしい」の 3 段階で、`CPUDifficulty` の値
（マレットの移動の速さ・反応の遅れ・狙いのぶれ・行き先の読みのずれ・大きさの使い分け）で調整できます。
CPU は守るときはマレットを大きく、打ちにいくときは小さくして速いシュートを打ちます。

## ルールと演出
初期画面のルールのカードで、5・7・10 点先取か 30 秒・1 分・1 分 30 秒の時間制かを選べます。
先取点の試合では「DEUCE」を ON にすると、あと 1 点同士（10 点先取なら 9 対 9）から 2 点差がつくまで続きます。
得点の赤と青の間に、先取点の試合なら何点先取か（POINT）、時間制なら残り時間（COUNTDOWN）が出ます。
時間制で時間切れのとき同点なら延長戦（OVERTIME・次の 1 点で勝ち）になります。

アプリを起動すると、まずタイトル画面が出ます（赤と青の帯に AIR HOCKEY のロゴと PRO の札、後ろを光るパックが飛び交い、
TAP TO START が点滅）。どこを押しても初期画面に進みます。結果画面の MENU からは初期画面に戻ります。

START を押すと、まず 2 秒の対戦カードが出ます（赤と青の帯が名前を乗せて差し込み、VS が叩きつけられ、下にルール。
最後に暗くなって対戦画面へ）。試合は「3・2・1 → GO!」のカウントダウン（数字 1 つに 1 秒。対戦画面が暗いところから出て 0.4 秒後に「3」）のあとに始まります。数字の間はマレットだけ動かせて、
パックを受ける側に矢印が出ます。パックは GO! で中央に現れ、GO! の文字が消えてから（0.8 秒後）送り出されます。

ゴールが決まると、決めた側の色で盤面が光り、入ったゴールから輪が広がって「GOAL!」の帯が出ます。
そのあとゴール直前の 0.9 秒をスロー再生します（決めた側の色の枠と、端に REPLAY と進み具合のバー。画面をタップで飛ばせます）。
延長戦（OVERTIME）と TIME UP も同じ帯で知らせます。演出はすべて一時停止中は止まります。
速いパックには打った側の色の軌跡が付き、小さいマレットでの速いショットとゴールでは盤面が揺れます。

## Android 版からの変更点
- 60/120Hz の画面でも速さが変わらないよう、ロジックは 1/60 秒刻みで進行
- 高速なパックがマレットをすり抜けないよう、移動を分割して当たり判定
- マレットに当たったパックはマレットの外側へ押し出す（効果音の連打を防止）
- ポーズからの再開でパックが中央に戻ってしまう問題を修正（ボタン名も Resume に）
- アプリがバックグラウンドに回ったら自動で一時停止
- 対戦履歴は新しい順に表示
