# `Lxxbv/xmlrpc` — XML-RPC 报文结构与跨语言互通工具箱

[![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

基于 [XML-RPC 规范原文](https://xmlrpc.com/spec.md) 从零独立实现的纯 MoonBit XML-RPC 协议库。零外部第三方依赖，核心协议包支持 `wasm`、`wasm-gc`、`js`、`native` 全后端，提供严格的字面量与结构校验、最小服务端方法分发、最小客户端封装以及符合规范的 HTTP/1.1 报文帧编解码。

---

## 1. XML-RPC 类型映射表

| XML-RPC 类型标签 | MoonBit 类型 | 规范允许编码 | 规范禁止行为（严格拒绝） |
|---|---|---|---|
| `<i4>` / `<int>` | `Value::Int(Int)` | 支持 `<i4>` 与 `<int>`、前导 `+`/`-`、前导零（如 `+42`, `007`, `-2147483648`） | 前后或中间空白、小数点、超出 32 位有符号范围（`-2147483648..2147483647`） |
| `<boolean>` | `Value::Bool(Bool)` | 仅 `"0"`（`false`）或 `"1"`（`true`） | `true`、`false`、`2`、`-1`、含空白 |
| `<string>` 或无标签 `<value>` | `Value::String(String)` | `<value><string>...</string></value>`、`<value>...</value>`、`<value/>`（保留空白与 XML 实体/字符引用） | 未闭合/非法字符引用（如 `&#0;`、`&#xD800;`、`&#X41;`） |
| `<double>` | `Value::Double(Double)` | 可选正负号的十进制小数（编码时自动展开，不输出科学计数法） | 科学计数法（`1e5`, `1.2E-3`）、`Inf`、`Infinity`、`NaN`、含空白 |
| `<dateTime.iso8601>` | `Value::DateTime(DateTime)` | 严格 `YYYYMMDDTHH:MM:SS`（含精确闰年 2 月 29 日校验） | 非法分隔符、时区后缀、非法月/日/时/分/秒（如平年 2 月 29 日、4 月 31 日） |
| `<base64>` | `Value::Base64(Bytes)` | RFC 4648 Base64，解码允许内部换行与空白，支持空 `<base64/>` | 非法字符、非 4 倍数长度、非法 `=` 填充位置 |
| `<array>` | `Value::Array(Array[Value])` | 任意层嵌套，支持空数组 `<array><data/></array>` | 缺失 `<data>` 或包含非 `<value>` 子元素 |
| `<struct>` | `Value::Struct(Map[String, Value])` | 任意层嵌套，成员顺序不影响语义相等，支持空结构体 `<struct/>` | `<member>` 缺 `<name>` 或 `<value>`、重复成员名 |

---

## 2. 请求 / 响应 / 故障报文对照

### 请求报文（`<methodCall>`）

```xml
<?xml version="1.0" encoding="UTF-8"?>
<methodCall>
  <methodName>math.add</methodName>
  <params>
    <param><value><i4>19</i4></value></param>
    <param><value><i4>23</i4></value></param>
  </params>
</methodCall>
```

```moonbit
let call = @xmlrpc.MethodCall::new("math.add", [
  @xmlrpc.Value::int(19),
  @xmlrpc.Value::int(23),
])
let xml_str = @xmlrpc.encode_call(call)
let decoded = @xmlrpc.decode_call(xml_str)
```

> `<methodName>` 严格限制为非空且仅包含 ASCII 字母、数字、`_`、`.`、`:`、`/`；编解码双向校验。

### 成功响应（`<methodResponse>`）

```xml
<?xml version="1.0" encoding="UTF-8"?>
<methodResponse>
  <params>
    <param><value><i4>42</i4></value></param>
  </params>
</methodResponse>
```

```moonbit
let ok = @xmlrpc.MethodResponse::success(@xmlrpc.Value::int(42))
let xml_str = @xmlrpc.encode_response(ok)
```

> 成功响应的 `<params>` 必须包含**恰好一个** `<param>`；空 `<methodResponse/>`、空 `<params/>`、多个 `<param>` 或同时出现 `<params>` 与 `<fault>` 均会被拒绝。

### 故障响应（`<fault>`）

```xml
<?xml version="1.0" encoding="UTF-8"?>
<methodResponse>
  <fault>
    <value>
      <struct>
        <member><name>faultCode</name><value><i4>100</i4></value></member>
        <member><name>faultString</name><value><string>Division by zero</string></value></member>
      </struct>
    </value>
  </fault>
</methodResponse>
```

```moonbit
let err = @xmlrpc.MethodResponse::fault(100, "Division by zero")
let xml_str = @xmlrpc.encode_response(err)
```

> `<fault>` 内部 `<value>` 必须是 `<struct>` 且**只能包含** `faultCode`（整数）与 `faultString`（字符串）两个成员；缺成员、多成员或类型不符均会被拒绝。

---

## 3. 包结构

| 包路径 | 职责 |
|---|---|
| `Lxxbv/xmlrpc` | 值模型（`Value`、`DateTime` 及日历算术）、报文模型（`MethodCall`、`MethodResponse`、`Fault`）、严格字面量校验与紧凑/缩进编解码 |
| `Lxxbv/xmlrpc/xml` | 完整 XML 1.0 解析器与序列化器（声明、处理指令 PI、注释、CDATA、DOCTYPE 与内部实体、Token 词法扫描、W3C C14N 规范化、DOM 路径查询） |
| `Lxxbv/xmlrpc/rpc` | 服务端路由分发（`Dispatcher`）、洋葱中间件管线、指标/追踪、录制回放（`Cassette`/`ReplaySession`）、强类型参数/结构体提取与流式构造器 |
| `Lxxbv/xmlrpc/http` | 符合 XML-RPC 1999 规范的 HTTP/1.1 帧封装、RFC 3986 `EndpointUrl`、RFC 9112 Chunked 传输编码、Basic Auth 与多端点 `HttpRouter` |
| `Lxxbv/xmlrpc/schema` | Service IDL 文本解析器、运行时路径级类型校验器、Markdown/IDL 文档生成与破坏性变更兼容性分析（`diff_schemas`） |
| `Lxxbv/xmlrpc/json_bridge` | 独立 RFC 8259 JSON 解析/序列化、Tagged 无损 / Natural 双向转换与 `JsonGateway` 协议转换网关 |
| `Lxxbv/xmlrpc/inspect` | 深度语义差分引擎、XML-RPC 报文合规审计画像与顺序无关 FNV-1a 64-bit 语义指纹 |
| `Lxxbv/xmlrpc/batch` | 客户端指数退避重试（`RetryingClient`）、LRU+TTL 响应缓存（`ResponseCache`/`CachedClient`）与顺序批处理编排器 |
| `Lxxbv/xmlrpc/codegen` | 从 `ServiceSchema` 一键生成 MoonBit 强类型客户端/服务端桩代码、Python 3 联调脚本与 `curl` 调试命令 |
| `Lxxbv/xmlrpc/conformance` | 内置 50 向量 XML-RPC 1999 / XML 1.0 / HTTP 规范合规自检引擎 |

---

## 4. Python 标准库 `xmlrpc` 跨语言互通演示

本库生成的 `<methodCall>`、成功 `<methodResponse>`、`<fault>` 以及 HTTP/1.1 POST 报文可直接与 Python 标准库 `xmlrpc.client` / `xmlrpc.server` 无缝互通。

例如，将本库 `examples/codec_dispatch` 编码出的 `<methodCall>` 报文交给 Python `xmlrpc.client.loads` 解析：

```python
import xmlrpc.client

xml_from_moonbit = """<?xml version="1.0" encoding="UTF-8"?>
<methodCall><methodName>inventory.summarize</methodName><params><param><value><struct><member><name>qty</name><value><i4>3</i4></value></member><member><name>name</name><value><string>MoonBit Widget &lt;v1&gt; &amp; Co.</string></value></member><member><name>tags</name><value><array><data><value><string>rpc</string></value><value><string>xml</string></value></data></array></value></member><member><name>price</name><value><double>12.5</double></value></member><member><name>tag_bytes</name><value><base64>TUIyNg==</base64></value></member><member><name>created_at</name><value><dateTime.iso8601>20261219T18:00:00</dateTime.iso8601></value></member></struct></value></param></params></methodCall>"""

params, method_name = xmlrpc.client.loads(xml_from_moonbit)
assert method_name == "inventory.summarize"
assert params[0]["name"] == "MoonBit Widget <v1> & Co."
assert params[0]["tag_bytes"].data == b"MB26"
assert params[0]["created_at"].value == "20261219T18:00:00"
```

反方向上，Python `xmlrpc.client.dumps((42, "中文 & <ok>"), methodname="demo.echo")` 生成的报文可直接由 `@xmlrpc.decode_call` 精确解析。

---

## 5. 快速开始与可运行示例

### 安装依赖

```bash
moon add Lxxbv/xmlrpc
```

### 构建与全后端测试

需要 MoonBit 工具链 `moonc >= 1.0.0-rc3`：

```bash
moon version --all
moon fmt --check
moon check --deny-warn --target all
moon test --target all
moon build
```

### 示例 1：全类型编解码与服务端分发

```bash
moon run examples/codec_dispatch
```

预期输出：

```text
=== Encoded <methodCall> ===
<?xml version="1.0" encoding="UTF-8"?>
<methodCall><methodName>inventory.summarize</methodName><params><param><value><struct><member><name>qty</name><value><i4>3</i4></value></member><member><name>name</name><value><string>MoonBit Widget &lt;v1&gt; &amp; Co.</string></value></member><member><name>tags</name><value><array><data><value><string>rpc</string></value><value><string>xml</string></value></data></array></value></member><member><name>price</name><value><double>12.5</double></value></member><member><name>tag_bytes</name><value><base64>TUIyNg==</base64></value></member><member><name>created_at</name><value><dateTime.iso8601>20261219T18:00:00</dateTime.iso8601></value></member></struct></value></param></params></methodCall>

=== Dispatched <methodResponse> ===
<?xml version="1.0" encoding="UTF-8"?>
<methodResponse><params><param><value><struct><member><name>label</name><value><string>MoonBit Widget &lt;v1&gt; &amp; Co.</string></value></member><member><name>in_stock</name><value><boolean>1</boolean></value></member><member><name>total_cost</name><value><double>37.5</double></value></member></struct></value></param></params></methodResponse>

=== Decoded Result ===
label=MoonBit Widget <v1> & Co., in_stock=true, total_cost=37.5
```

### 示例 2：客户端调用、HTTP 帧封装与故障处理

```bash
moon run examples/client_fault
```

预期输出：

```text
math.div(84, 2) => 42
Caught RemoteFault: code=100, message="Division by zero"
Caught RemoteFault: code=-32601, message="Method not found: math.pow"
```

### 示例 3：跨语言互通标准测试向量（缩进格式化输出）

```bash
moon run examples/interop_vectors
```

输出可直接粘贴至 Python `xmlrpc.client.loads` 校验的标准 `<methodCall>`、成功 `<methodResponse>` 与 `<fault>` 格式化报文。

### 示例 4：全栈工具箱演示（IDL -> JSON 网关 -> 报文审计 -> 50 向量合规自检 -> 代码生成）

```bash
moon run examples/toolbox_showcase
```

更多报文语法与错误码详情见 [docs/wire-format.md](docs/wire-format.md)。

---

## 6. 参考来源与许可证

- **协议规范**：[XML-RPC Specification](https://xmlrpc.com/spec.md)
- **互通对照工具**：仅使用 Python 标准库 `xmlrpc.client` / `xmlrpc.server`（PSF License）进行双向差分与网络互通验证。
- **原创声明**：本项目为独立编写的纯 MoonBit 实现，未复制任何上游实现源码。
- **许可证**：[Apache-2.0](LICENSE)
