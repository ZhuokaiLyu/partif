# Contributions

欢迎反馈误选、漏选和可用性问题。只用虚构信息复现，避免在公开问题中粘贴真实文件、身份信息、令牌和日志。请写明系统版本、输入格式、操作、期望与实际结果。

Use synthetic fixtures only. Include one positive and one negative case with new matching rules. If a change touches export, keep the byte-equality and visible-pixel checks. If it touches disclosure comparisons, test both keep-only and blackout modes. Runtime features should remain offline. See [test instructions](docs/Tests.md) and [security boundaries](SECURITY.md).
