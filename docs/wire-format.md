# XML-RPC Wire Format & Error Reference

本参考文档面向 `Lxxbv/xmlrpc` 使用者，整理核心报文语法、字面量规则、错误变体与常见故障码。

---

## 1. 报文顶层结构

| 报文类型 | 根元素 | 合法子元素 | 禁止结构 |
|---|---|---|---|
| 请求 | `<methodCall>` | 恰好 1 个 `<methodName>` + 0 或 1 个 `<params>` | 缺失/重复 `<methodName>`、未知子元素 |
| 成功响应 | `<methodResponse>` | 恰好 1 个 `<params>`，内部恰好 1 个 `<param>` | 空 `<methodResponse/>`、空 `<params/>`、多个 `<param>` |
| 故障响应 | `<methodResponse>` | 恰好 1 个 `<fault>`，内部 `<value>` 为仅含 `faultCode`(int) 与 `faultString`(string) 的 `<struct>` | 同时出现 `<params>` 与 `<fault>`、缺成员/多成员/类型不符 |

---

## 2. 标量字面量与合法编码规则

| 类型 | 合法示例 | 明确拒绝 |
|---|---|---|
| `<i4>` / `<int>` | `42`, `+42`, `007`, `-2147483648`, `2147483647` | ` 42`, `42 `, `1.0`, `2147483648`, `-2147483649` |
| `<boolean>` | `0`, `1` | `true`, `false`, `2`, `-1`, ` 1` |
| `<string>` / 无标签 `<value>` | `<value><string>hi</string></value>`, `<value>hi</value>`, `<value/>` | 含非法 XML 1.0 控制字符（如 `\u{0000}`） |
| `<double>` | `-12.214`, `+3.14`, `0`, `.5`, `5.` | `1e5`, `1.2E-3`, `Inf`, `Infinity`, `NaN`, ` 1.5` |
| `<dateTime.iso8601>` | `19980717T14:08:55`, `20240229T23:59:59`, `20000229T12:00:00` | `1998-07-17T14:08:55`, `20230229T12:00:00`, `19000229T12:00:00` |
| `<base64>` | `SGVsbG8=`, 含换行/空格的标准 Base64, `<base64/>` | 长度非 4 倍数、非法字符、`=` 出现在中间 |

---

## 3. 错误类型与标准故障码

### 核心编解码错误（`XmlRpcError`）

- `XmlParseError`：底层 XML 1.0 语法或安全错误（标签错配、未闭合、重复属性、保留 `xml` PI 目标、非法实体/字符引用、外部 XXE/循环实体、超限嵌套等）
- `InvalidMethodName`：`<methodName>` 为空或包含 `[A-Za-z0-9_.:/]` 之外的字符
- `InvalidInt` / `InvalidDouble` / `InvalidBool` / `InvalidDateTime` / `InvalidBase64`：对应标量字面量不合法
- `InvalidStructure` / `InvalidFault` / `UnsupportedType` / `DuplicateMember`：报文结构违规或非标准扩展（如 `<nil/>`）

### 服务端默认故障码（`@rpc`）

| 常量 | 数值 | 含义 |
|---|---|---|
| `FAULT_PARSE_ERROR` | `-32700` | 请求 XML 语法错误 |
| `FAULT_INVALID_REQUEST` | `-32600` | XML-RPC 请求结构或参数字面量不合法 |
| `FAULT_METHOD_NOT_FOUND` | `-32601` | 未注册的目标方法名 |
| `FAULT_INVALID_PARAMS` | `-32602` | 方法参数个数或类型不匹配 |
| `FAULT_INTERNAL_ERROR` | `-32603` | 服务端内部编码错误 |
