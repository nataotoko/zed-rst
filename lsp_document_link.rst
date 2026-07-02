==================================================
Zed における reST の LSP 経由 clickable link 調査
==================================================

:日付: 2026-07-02
:調査対象:
   - zed-rst (commit f1c9b8e 時点, ``src/rst.rs``)
   - esbonio 2.1.0 (uv tool 実体: ``C:/Users/natao/AppData/Roaming/uv/tools/esbonio/Lib/site-packages``)
   - Zed main branch source (``crates/editor/src/hover_links.rs``)
   - inpiece/docs (Sphinx 9.0.4, docutils 0.22.4, ``C:/Users/natao/d/inpiece/.venv``)
:注意: Zed 側の挙動は source 解析と公開 PR に基づく。inpiece project 上での実測は未実施。

結論
====

``:doc:`` が clickable になるのは、esbonio language server が返す LSP ``textDocument/documentLink`` を Zed が表示しているもの。zed-rst extension 自体は esbonio の起動と設定転送のみで、link 機能の実装を持たない。

さらに重要な発見として、Zed は DocumentLink target の file URI に付いた fragment (``#L10`` / ``#L10:5`` / ``#10,5``) を行・桁位置として解釈して jump できる。esbonio が ``:ref:`` を documentLink 対象外にしている理由「documentLink API は file 内位置を指せない」は、Zed に関しては成立しない。

仕組み
======

Zed 側
------

- ``textDocument/documentLink`` 対応は zed-industries/zed PR #56011 で追加。既定で有効、``"lsp_document_links": false`` で無効化可能。server が dynamic registration を使う場合の対応は PR #57749。
- cmd/ctrl+click 時の解決順: LSP document link が最優先、次に go-to-definition、最後に editor native の URL 検出 (linkify) と file path 検出 (``PathWithPosition``、``:row:col`` 接尾辞対応)。
- ``hover_links.rs`` の ``document_link_target_to_hover_link()`` は target が ``file://`` URI の場合、fragment を ``parse_uri_fragment_position()`` で 0-based position に変換し ``HoverLink::LspLocation`` として開く。fragment が無ければ file 先頭。``file://`` 以外は URL として開く。

esbonio 側 (2.1.0)
------------------

実装根拠 (path は site-packages 相対、行番号は 2.1.0 のもの):

- ``esbonio/server/features/rst/roles.py:185`` — ``document_link()``: 文書の各行を ``RST_ROLE`` regex で走査し、target 部分の範囲を ``DocumentLink`` として返す。
- ``esbonio/server/features/sphinx_support/roles.py:146-170`` — ``ObjectsProvider.resolve_target_link()``: local target で link になるのは ``std:doc`` (= ``:doc:``) のみ。165-168 行の comment に「``:ref:`` 等は documentLink API が file 内位置を指せないため対象外」と明記。intersphinx project の object は外部 URL への link になる。
- ``esbonio/sphinx_agent/handlers/roles.py:91-95`` — ``:download:`` に filepath provider を配線。
- ``esbonio/sphinx_agent/handlers/directives.py:128-130`` — directive 引数の filepath provider は ``image`` / ``figure`` / ``include`` / ``literalinclude`` に配線。
- ``esbonio/server/features/rst/directives.py:134`` — directive 引数版の ``document_link()``。
- ``esbonio/server/features/rst/roles.py:137`` — role target の ``textDocument/definition``。objects DB の location を返す (``sphinx_support/roles.py:48-101``)。

LSP 経由で clickable になるもの (esbonio 2.1.0 現状)
----------------------------------------------------

.. list-table::
   :header-rows: 1
   :widths: 12 30 58

   * - LSP method
     - 構文
     - 挙動
   * - documentLink
     - ``:doc:`` (local, alias 形式含む)
     - 対象 .rst の file URI へ。link として下線表示
   * - documentLink
     - ``:download:``
     - file path へ。存在しない path でも link になり tooltip が "Path does NOT exist"
   * - documentLink
     - intersphinx の role target
     - 外部 project の URL へ
   * - documentLink
     - ``.. image::`` ``.. figure::`` ``.. include::`` ``.. literalinclude::`` の引数
     - file path へ
   * - definition
     - role target 全般 (objects DB に location がある object のみ)
     - cmd/ctrl+click で jump。link の下線表示はない

前提・制約
----------

- esbonio が Sphinx project (conf.py) を build できていること。project 未検出 (``get_project()`` が None) では全 feature が沈黙する。
- objects DB は build cache に永続化されるため、stale な cache は stale な結果を返す (zed-rst README の Troubleshooting 参照)。
- role/directive の検出は doctree 非依存の行単位 regex なので、literal block 内の記述例も link 化される (false positive)。
- Sphinx build は ``esbonio.sphinx.pythonCommand`` の python で子 process (sphinx agent) として実行される。未設定時は esbonio 自身の interpreter (``sys.executable``) に fallback する (``server/features/sphinx_manager/config.py:102-117``)。uv tool の esbonio venv には Sphinx が入っていないため、fallback のままでは build 不能。agent module は server が PYTHONPATH 注入で供給するので、project venv 側に esbonio を入れることは必須ではない (同 config.py:141-154)。
- inpiece は ``.zed/settings.json`` で ``lsp.esbonio.binary`` を ``.venv/Scripts/esbonio.exe`` に、``pythonCommand`` を ``.venv/Scripts/python.exe`` に向けて解決済み。ただし extension 提供 server に対する binary override の有効性は同 file の comment 自身も「未検証」としている。

inpiece/docs における :ref: / `...`_ の autolink 可否
=====================================================

使用構文の棚卸し
----------------

- ``:doc:`` — SPEC.rst:21 (alias 形式)
- ``:ref:`` — SPEC.rst:21,37,46 / DESC.rst:16。target は autosectionlabel (``autosectionlabel_prefix_document = True``) と conf.py 独自の ``register_sections_as_label`` (delimiter ``--``) が生成する label (例: ``SPEC:SPEF``)
- 名前付き hyperlink reference — SPEC.rst:21 の ``仕様_``、SPEC.rst:47 の ```仕様参照子`_``。docs 内に ``.. _仕様:`` 型の明示 target は無く、conf.py の ``UnderscoreTermFallback`` transform が DESC.rst の ``.. glossary::`` の term (``std:term``) に解決する
- 埋め込み URI 型 anonymous reference — ARCH.rst:5,8,93 / SPEC.rst:112,141 の ```SPEC.rst <SPEC.rst>`__``、ARCH.rst:70-71 の ```</scripts/setup.sh>`__``
- 外部 URL target — ARCH.rst:101-104 / SPEC.rst:152 の ``.. _Python: https://www.python.org/`` 等

現状の可否と理由
----------------

.. list-table::
   :header-rows: 1
   :widths: 30 12 58

   * - 構文
     - 現状
     - 理由 (実装根拠)
   * - ``:doc:`` (SPEC.rst:21)
     - 可
     - documentLink 対象 (std:doc)。build 成功が前提
   * - ``:ref:``
     - 不可
     - 下記「:ref: が効かない理由」参照。documentLink は明示除外、definition も二重に外れる
   * - ``仕様_`` ```仕様参照子`_``
     - 不可
     - esbonio の feature は ``RST_ROLE`` / ``RST_DIRECTIVE`` regex にのみ反応し、hyperlink reference を扱う feature が存在しない (``RST_DEFAULT_ROLE`` は定義のみで未使用)。glossary term への解決は conf.py の build 時 transform であり esbonio は関知しない
   * - ```SPEC.rst <SPEC.rst>`__``
     - LSP では不可
     - 同上 (role ではない)。ただし Zed native の filename 検出 (``find_file``) で "SPEC.rst" 部分が cmd+click で開ける可能性あり (要実測)
   * - ``.. _Python: https://...`` の URL 部分
     - 可 (LSP 外)
     - Zed native の URL 検出 (linkify) による。esbonio は無関係

:ref: が効かない理由
--------------------

1. **documentLink**: ``sphinx_support/roles.py:165-168`` で local target は ``std:doc`` のみに限定され、``:ref:`` (``std:label``) は意図的に除外されている。
2. **definition**: 配線自体はある (``sphinx_agent/handlers/domains.py:200-230`` で ``:ref:`` に ``objects`` provider、obj_types = ``std:label``) が、inpiece では二重に外れる:

   a. **location 未記録** — agent は ``nodes.target`` (refid 付き) の位置しか記録しない (``sphinx_agent/handlers/domains.py:66-89``)。autosectionlabel (``sphinx/ext/autosectionlabel.py:69-70``) と conf.py の ``register_sections_as_label`` (conf.py:111-112) はどちらも ``domain.labels`` へ直接登録するだけで target node を作らない。location が NULL の row は definition の結果から skip される (``sphinx_support/roles.py:89-91``)。
   b. **名前正規化の不一致** — label 名は ``fully_normalize_name()`` で小文字化されて登録される (docutils/nodes.py:3044-3046、例: ``spec:spef``)。一方 esbonio の SQL は入力 verbatim (``SPEC:SPEF``) の等値比較 (SQLite 既定の BINARY 照合) なので大文字混じりの参照は miss する。Sphinx 本体は解決時に正規化するため build は通る。

autolink にできるか (実現可能性)
--------------------------------

**できる。ただし esbonio 側の拡張が必要。** Zed が fragment 付き file URI で位置 jump できる以上、client 側の障害はない。経路は 3 つ:

1. **esbonio server の module 拡張 (fork 不要、推奨)**

   - ``esbonio server --include <module>`` で ``esbonio_setup()`` を持つ任意 module を追加読み込みできる (``esbonio/cli/server.py:36-53,78-79``)。
   - 追加 feature が ``document_link()`` を実装し、``:ref:`` と hyperlink reference を regex で拾い、objects DB (``project.get_db()``) や文書内 scan で解決して ``file:///...#L<line>`` を返せば、Zed では該当行まで jump する autolink になる。
   - 課題: ``std:label`` / ``std:term`` の location が DB に無い (上記 2a) ため、正確な行への link には agent 側の記録追加 (経路 2) が必要。file 先頭への link で妥協するなら server 拡張のみで完結する (``std:label`` は ``domain.get_objects()`` 由来の docname を持つので docname → file URI は解決可能)。
   - Zed からの引数追加: zed-rst の ``language_server_command()`` を変更するか、Zed settings の ``lsp.esbonio.binary.arguments`` override (extension 提供 server への override 可否は要実測)。

2. **sphinx agent 側の location 記録拡張**

   - inpiece の conf.py は既に ``setup(app)`` を持つので、そこから section label / glossary term の位置を esbonio の DB に書き足すことは技術的に可能 (``app.esbonio.db`` への依存 = esbonio internal API 依存が難点)。
   - あるいは esbonio 本体への patch / 経路 3 と併用。

3. **upstream 提案**

   - Zed が fragment を解釈する事実 (``hover_links.rs`` の ``parse_uri_fragment_position``) を根拠に、``:ref:`` の documentLink 化 (client 依存挙動なので opt-in 設定) を esbonio に提案する。除外理由の comment は「API の制約」だが、実際は client 依存であり Zed では成立しない。
   - 併せて 2b の名前正規化 (query 前に ``lower()`` するか NOCASE 照合) は単独でも bug fix として提案価値がある。

実装 (2026-07-02 追記)
======================

経路 1・2 は本 repo の ``lsp/`` 以下に実装済み:

- ``lsp/esbonio_zed_links.py`` — 経路 1。``esbonio server --include esbonio_zed_links`` で読み込む server feature。``:ref:`` 系 role (objects DB 解決、location があれば ``#L<line>`` fragment 付き) と hyperlink reference (同一 file 内 ``.. _name:`` scan → objects DB の順で解決)、埋め込み target (URL / path) を documentLink 化する。
- ``lsp/esbonio_object_locations.py`` — 経路 2。conf.py の ``extensions`` に追加する Sphinx 拡張。build-finished (priority 999、DomainObjects.commit の後) に ``std:label`` / ``std:term`` の location を doctree pickle から求めて objects table に UPDATE する。esbonio agent 外の build では何もしない。上記 2a (location 未記録) を解消し、2b (照合 miss) は経路 1 側の正規化 query で解消。
- 配線手順は README の "Precise document links" 節。zed-rst extension 自体も ``lsp.esbonio.binary`` (path/arguments/env) を尊重するよう変更済みのため、binary override の有効性が Zed core 依存という懸念 (75 行目) は解消。
- 検証: ``lsp/tests/run_tests.sh`` (fixture build → location 行番号・解決結果の assert、22 件 PASS)。docutils の行番号は node 型で癖がある実測結果 (section/title は underline 行、term は 1 行手前) を ``_adjusted_line()`` で補正している。

call outline
------------

経路 1: ``esbonio_zed_links`` (textDocument/documentLink 要求時)::

   Zed editor (link 下線表示 / cmd+click)
     |
     |  textDocument/documentLink (JSON-RPC, stdio)
     v
   esbonio server: setup.py on_document_link()
     |    全 LanguageFeature を巡回して結果を連結
     |
     +--> RstRoles.document_link()              # 既存: :doc: / :download: / intersphinx
     |
     +--> ZedDocumentLinks.document_link()      # 本実装 (--include esbonio_zed_links)
           |
           +- manager.get_project(uri)          # 未 build project なら即 None -> 沈黙
           +- scan_explicit_targets(doc.lines)  # 同一 file の ".. _name:" を事前 scan
           |
           +- [role pass]  行ごとに RST_ROLE.finditer()
           |     |
           |     +- _role_link(name, label)
           |          +- roles.resolve_target_link()      # 非 None = 既存 feature が link 化済み -> skip
           |          +- _role_obj_types()
           |          |    +- roles.get_role()             # roles table -> objects provider の obj_types
           |          +- find_object(project, obj_types, label)
           |               +- project.get_db()             # aiosqlite -> esbonio.db
           |               +- SELECT name, docname, location FROM objects
           |               |    WHERE domain:objtype IN (...) AND (name = verbatim OR name = normalized)
           |               +- location あり -> "file:///...#L<line>"    # 経路 2 が記録した行
           |               +- location 無し -> project.docname_to_uri() # file 先頭へ fallback
           |
           +- [reference pass]  行ごとに HYPERLINK_REF.finditer()
                 |    (inline literal / role の claimed span と重なる match は除外)
                 |
                 +- _reference_link(match)
                      +- simple/phrase 名前付き -> resolve_named(name)
                      |    +- local_targets lookup         # hit -> "<この doc の uri>#L<line>"
                      |    +- find_object(std:label, std:term)
                      +- 埋め込み target -> resolve_embedded(target)
                           +- URL scheme -> そのまま
                           +- path 解決 (doc 相対 / "/" は srcdir 相対) + 存在確認 -> file URI
     |
     |  DocumentLink[] (target に #L<line> fragment)
     v
   Zed: hover_links.rs
     +- document_link_target_to_hover_link()
     +- parse_uri_fragment_position()           # #L<line> を 0-based 位置に変換して jump

経路 2: ``esbonio_object_locations`` (Sphinx build 時)::

   esbonio server (SphinxManager)
     |
     |  JSON-RPC (stdio) で build 指示
     v
   sphinx agent process: SphinxHandler.build_sphinx_app()
     +- app.build()        # esbonio.sphinx_agent.app.Sphinx / app.esbonio.db = sqlite3
          |
          |  event: doctree-read
          +--> DomainObjects.doctree_read()          # 既存: nodes.target (refid 付き) のみ位置記録
          |      (autosectionlabel / glossary は target node を作らない -> 記録されない = 課題 2a)
          |
          |  event: build-finished  (priority 500)
          +--> DomainObjects.commit()
          |      +- objects table を全 clear + INSERT  # std:label / std:term は location = NULL
          |
          |  event: build-finished  (priority 999)     # commit の後に走るのが要点
          +--> esbonio_object_locations.record_locations()
                 +- getattr(app, "esbonio", None)      # None (素の sphinx-build) なら即 return
                 +- std = env.get_domain("std")
                 |    +- std.labels / std.anonlabels        # name -> (docname, node_id)
                 |    +- std.objects[("term", name)]        # glossary term
                 +- SELECT rowid, ... FROM objects WHERE location IS NULL
                 +- docname が env.all_docs 外 (genindex 等) は skip
                 +- _find_location(docname, node_id)
                 |    +- env.get_doctree(docname)      # doctree pickle 読込 (incremental build でも揃う)
                 |    +- doctree.ids[node_id] -> findall() で line を持つ最初の node
                 |    +- _adjusted_line()              # 実測補正: section/title -2, term 0, 他 -1
                 +- UPDATE objects SET location = ? WHERE rowid = ? ; commit()
     |
     v
   esbonio.db (objects.location) <-- 経路 1 の find_object() と既存 definition がここを参照

2 経路の接点は ``esbonio.db`` の ``objects.location`` 列: 経路 2 が build 毎に書き、経路 1 が要求毎に読んで ``#L<line>`` fragment に変換する。

補足
====

- **completion と definition は非対称**: target 補完 (``suggest_targets()``) は location を要求しないため、``:ref:`` の補完は definition が効かない状態でも機能する (``sphinx_support/roles.py:227-267``)。補完候補は小文字化済みの label 名 (例: ``spec:spef``) なので、補完に従って書けば上記 2b の照合 miss は起きない (2a の location 未記録は残る)。
- ``:doc:`` の target 補完は常に絶対参照 ``/docname`` を挿入する (``sphinx_support/roles.py:253-256``)。
- documentLink の tooltip ("Path does NOT exist" 等) は client が tooltip 対応 (``DocumentLinkClientCapabilities.tooltipSupport``) を宣言した場合のみ付与される (``rst/roles.py:217``)。Zed が宣言するかは未確認。
- 経路 1 の ``--include`` 注入は、inpiece が既に使っている ``lsp.esbonio.binary`` override の ``arguments`` を ``["server", "--include", "<module>"]`` に変える形でも実現できる (override が有効である前提)。

参考
====

- https://github.com/zed-industries/zed/pull/56011 (LSP document links 対応)
- https://github.com/zed-industries/zed/issues/33587 (要望 issue)
- https://github.com/zed-industries/zed/blob/main/crates/editor/src/hover_links.rs (fragment 位置解釈の実装)
- esbonio 2.1.0 実体: ``C:/Users/natao/AppData/Roaming/uv/tools/esbonio/Lib/site-packages/esbonio``
- 補足: uv の venv 直下には全 file を ignore する ``.gitignore`` があり、ripgrep 系 tool (Glob/Grep) はこれを尊重して空振りする。venv 内調査は明示 path 指定が必要。
