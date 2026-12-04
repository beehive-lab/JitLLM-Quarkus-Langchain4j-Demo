# Quarkus + LangChain4j + JitLLM Demos

A collection of Quarkus applications that drive [JitLLM](https://github.com/beehive-lab/jitllm) via the
[quarkus-langchain4j](https://github.com/quarkiverse/quarkus-langchain4j) `jitllm` provider. Each demo lives under
`demos/` as its own Maven module and can be built once at the repo root and run independently.

Inspired by: <https://docs.quarkiverse.io/quarkus-langchain4j/dev/quickstart-summarization.html>

## Demos at a glance

| Module | What it shows | Model | Default prompt |
|---|---|---|---|
| [`demos/chat-summarization`](demos/chat-summarization) | Blocking chat-model summarization service | Llama 3.2 1B F16 | `SampleTextToSummarize.txt` |
| [`demos/streaming-summarization`](demos/streaming-summarization) | Token-streaming summarization service | Llama 3.2 1B F16 | `SampleTextToSummarize.txt` |
| [`demos/tool-demo-ls`](demos/tool-demo-ls) | Tool calling — LLM invokes a `listDirectory` tool | Qwen3 4B Q8_0 | `Show me what is inside /tmp` |
| [`demos/java-coder-demo`](demos/java-coder-demo) | Code generation, then `writeFile` / `buildAndRun` tool calls | Qwen3 4B Q8_0 | `Write a Java class to print HelloWorld` |
| [`demos/java-coder-iterative`](demos/java-coder-iterative) | Generate → compile → ask LLM to fix on error (up to 3 attempts) | Qwen3 4B Q8_0 | `Write a matrix multiplication Java program` |
| [`demos/gh-pr-code-reviewer`](demos/gh-pr-code-reviewer) | Code review of a real GitHub pull request, with streamed reasoning | Qwen3.8 27B Q4_0 | a pull request link (required) |

The other demos reserve 8 GB of device memory (`device-memory`); `gh-pr-code-reviewer` reserves 22 GB and needs a
24 GB GPU: its model file alone is 16 GB.

## 1. Prerequisites

Java 25 and your GPU's driver: NVIDIA (CUDA, with the CUDA toolkit for its NVRTC compiler), any OpenCL GPU,
or Apple silicon (Metal). Nothing else to install: no TornadoVM SDK, no `TORNADOVM_HOME`, and no local
build of quarkus-langchain4j. Maven fetches everything below.

```bash
sdk install java 25.0.2-open
sdk use     java 25.0.2-open
java -version   # openjdk 25 ...
```

### Versions

| Component | Version | Source |
|---|---|---|
| Quarkus | 4.0.0 | Maven Central |
| quarkus-langchain4j (`jitllm` provider) | 2.0.0 | Maven Central |
| `io.github.beehive-lab:jitllm` | 3.1.0-jdk22plus | Maven Central |
| TornadoVM (`tornado-runtime`, CUDA, OpenCL and Metal drivers, cuBLAS, cuDNN, MLX) | 8.2.0-jdk22plus | Maven Central |

All are pinned in the root [`pom.xml`](pom.xml). TornadoVM is a dependency of every demo: jitllm declares
it `provided`, so the application adds it. Its drivers reach the GPU through the vendor's own library
with Java's foreign-function API, which is why no SDK is needed. These demos build on JDK 25, so they use
the `jdk22plus` line of jitllm and TornadoVM.

`jitllm` is pinned explicitly: the extension picks its JitLLM line through a JDK profile in its own parent,
which is not reliable to inherit. A locally installed jar that reuses one of these coordinates (e.g. a
`jitllm` built from JitLLM `main`) shadows the published one and surfaces as a runtime `NoSuchMethodError`
/ `ClassNotFoundException`, not a build failure.

### Choosing the GPU backend

All three TornadoVM drivers are in each demo, and the run scripts pick the backend through
[`scripts/jvm-args.sh`](scripts/jvm-args.sh): Metal on macOS; CUDA where NVIDIA's driver and the CUDA
toolkit's NVRTC are installed; otherwise OpenCL. To choose one, set `JITLLM_BACKEND`:

```bash
JITLLM_BACKEND=opencl scripts/run-tool-demo-ls.sh
```

TornadoVM runs the backend ranked first and does not fall back from it, so that backend must work on the
machine. Without a ranking it puts OpenCL first, which on a Mac is Apple's deprecated OpenCL; that is why
the scripts pass `-Dtornado.<backend>.priority`. `quarkus:dev` gets the same ranking from the root
`pom.xml`: Metal on macOS, CUDA where NVIDIA's driver is loaded, otherwise OpenCL
(`-Dtornadovm.backend.priority=...` overrides it).

## 2. Build all demos

From the repo root:

```bash
./mvnw clean install
```

This produces a runnable `target/quarkus-app/quarkus-run.jar` inside each `demos/<demo>/` directory.

> **Models:** each demo downloads its GGUF model to `~/.langchain4j/models/` on first launch. To reuse a
> GGUF you already have, put it (or a symlink to it) where the cache expects it, next to an empty
> `.finished` marker, e.g. `~/.langchain4j/models/ggml-org_Qwen3-4B-GGUF/Qwen3-4B-Q8_0.gguf`. Model name
> and quantization are fixed at build time, so rebuild after changing them.

## 3. Run a demo

Two equivalent options for every demo: the helper script under `scripts/`, or `java "@$(scripts/jvm-args.sh)" ... -jar ...`
directly. The argfile holds the three JVM options the demos need (see [Choosing the GPU backend](#choosing-the-gpu-backend)):

```bash
--enable-native-access=ALL-UNNAMED
--add-modules jdk.incubator.vector
-Dtornado.metal.priority=3 ...   # or cuda first, per platform
```

### chat-summarization (blocking)

```bash
scripts/run-chat-summarization.sh
```

With batched prefill-decode (runtime properties, no rebuild needed):

```bash
java "@$(scripts/jvm-args.sh)" \
    -Dquarkus.langchain4j.jitllm.chat-model.prefill-decode=true \
    -Dquarkus.langchain4j.jitllm.chat-model.prefill-batch-size=32 \
    -jar demos/chat-summarization/target/quarkus-app/quarkus-run.jar
```

### streaming-summarization (token-streamed)

```bash
scripts/run-streaming-summarization.sh
```

### tool-demo-ls (tool calling)

```bash
scripts/run-tool-demo-ls.sh                          # default: "Show me what is inside /tmp"
scripts/run-tool-demo-ls.sh "Show me what is inside $HOME/Desktop"
```

The prompt is forwarded to the demo. `log-requests` / `log-responses` are enabled in this demo's
`application.properties`, so the full tool-call round-trip is visible in the Quarkus log. The tool
returns at most 100 entries, so that the listing fits in the model's context.

### java-coder-demo (generate + write + run)

```bash
scripts/run-java-coder-demo.sh                       # default: "Write a Java class to print HelloWorld"
scripts/run-java-coder-demo.sh "Write a matmul in Java"
```

### java-coder-iterative (generate → compile → fix loop)

```bash
scripts/run-java-coder-iterative.sh                  # default: matrix multiplication
scripts/run-java-coder-iterative.sh "Write a quicksort in Java"
```

### gh-pr-code-reviewer (review a GitHub pull request)

```bash
scripts/run-gh-pr-code-reviewer.sh https://github.com/beehive-lab/TornadoVM/pull/1132
scripts/run-gh-pr-code-reviewer.sh https://github.com/owner/repo/pull/123 --max-diff-chars 30000
```

Fetches the pull request and its diff from the GitHub REST API, then streams the model's reasoning
(dimmed) and a Markdown review: summary, findings with severity and `path:line`, verdict. Set
`GITHUB_TOKEN` for private repositories or to lift GitHub's unauthenticated rate limit. Expect minutes,
not seconds, per review; see [its README](demos/gh-pr-code-reviewer/README.md).

## 4. Dev mode (no need to repackage)

Each module can also be run via `quarkus:dev`, which is handy when iterating on a single demo:

```bash
cd demos/tool-demo-ls
../../mvnw quarkus:dev -Dquarkus.args="Show me what is inside /tmp"
```

## 5. Tuning

Each demo has its own `src/main/resources/application.properties`. Common knobs:

- `quarkus.langchain4j.jitllm.chat-model.model-name` — Hugging Face GGUF repo (e.g. `ggml-org/Qwen3-4B-GGUF`)
- `quarkus.langchain4j.jitllm.chat-model.quantization` — `Q8_0`, `F16`, ...
- `quarkus.langchain4j.jitllm.chat-model.temperature`, `.top-p`
- `quarkus.langchain4j.jitllm.chat-model.max-tokens` — also the context length: prompt, tool results and
  answer must fit in it together. When they do not, the model returns an empty answer.
- `quarkus.langchain4j.jitllm.chat-model.device-memory` — TornadoVM heap, tune to your GPU. The extension
  sets this itself, so the `-Dtornado.device.memory` JVM flag is ignored (its 4GB default is too small
  for the F16 and 4B models used here).
- `quarkus.langchain4j.jitllm.chat-model.prefill-decode=true` and `.prefill-batch-size=<N>` — enable
  (batched) prefill-decode.
- `quarkus.langchain4j.jitllm.chat-model.enable-thinking` — Qwen3 reasoning phase, off by default.

### Choosing a model for the tool-calling demos

The tool demos default to Qwen3-4B Q8_0, which on JitLLM 1.0.2 calls the tool once, reads the result and
answers from it. Smaller models do not complete the round trip reliably:

| Model | Behaviour in the tool demos |
|---|---|
| Qwen3-4B Q8_0 | Correct tool call and a correct final answer in all three demos |
| Qwen3-1.7B Q8_0 | Correct tool calls; answers are thinner (e.g. reports the class name as the program output) |
| Qwen3-0.6B F16 | Round trip works in `tool-demo-ls`; the coder demos generate broken code or skip `buildAndRun` |
| Llama 3.2 3B Q8_0 | Calls the tool once, then describes the call instead of reporting the result |
| Llama 3.2 1B Q8_0/F16 | Keeps re-calling the tool until LangChain4j stops it: `exceeded 10 sequential tool executions` |

The two summarization demos use no tools and run well on Llama 3.2 1B F16.

## 6. Tested with

No TornadoVM SDK, `TORNADOVM_HOME` unset, everything from Maven Central (built from an empty local Maven
repository): JDK 25.0.2, Quarkus 4.0.0, quarkus-langchain4j 2.0.0, JitLLM 3.1.0-jdk22plus, TornadoVM
8.2.0-jdk22plus.

- Apple silicon, Metal: `chat-summarization`, `streaming-summarization`, `tool-demo-ls`, `java-coder-demo`
  and `java-coder-iterative` through their run scripts, and `tool-demo-ls` in `quarkus:dev`.
- RTX 5080 Laptop GPU (16 GB), Ubuntu, NVIDIA driver 580, CUDA 13: the same five demos on CUDA (cuBLAS
  used for prefill), `chat-summarization` and `tool-demo-ls` on OpenCL (`JITLLM_BACKEND=opencl`), and
  `tool-demo-ls` in `quarkus:dev` (CUDA).

`gh-pr-code-reviewer` needs a 24 GB GPU and was not run in this setup; it was last tested on an RTX 5090
Laptop GPU (24 GB) with a TornadoVM 8.2.0 SDK, with
`-Dquarkus.langchain4j.jitllm.chat-model.reasoning-effort=low` on a 2-file pull request.
