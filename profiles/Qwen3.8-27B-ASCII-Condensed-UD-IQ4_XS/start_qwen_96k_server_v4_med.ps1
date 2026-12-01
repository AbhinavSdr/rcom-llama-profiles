# ==============================================================================
# 0. Instance Cleanup (Prevents Port 8080 & VRAM Collisions)
# ==============================================================================
$existing = Get-Process -Name "llama-server" -ErrorAction SilentlyContinue
if ($existing) {
    $existing | Stop-Process -Force
    Start-Sleep -Seconds 2
}

# ==============================================================================
# 1. Environment & Runtime Paths
# ==============================================================================
$env:PATH = "C:\Program Files\AMD\ROCm\7.2\bin;C:\LLM\llama.cpp\build\bin;$env:PATH"
$env:ROCR_VISIBLE_DEVICES = "0"
$env:GPU_MAX_HW_QUEUES = "2"
$env:DEBUG_HIP_FORCE_ASYNC_QUEUE = "1"

# Medium reasoning effort preserves full coding & debugging depth
$env:LLAMA_ARG_CHAT_TEMPLATE_KWARGS = '{"reasoning_effort":"medium"}'

# ==============================================================================
# 2. File & Executable Paths
# ==============================================================================
$SERVER_BIN   = "C:\LLM\llama.cpp\build\bin\llama-server.exe"
$MODEL_PATH   = "C:\LLM\models\Qwen3.8-27B-ASCII-Condensed-UD-IQ4_XS.gguf"
$TEMPLATE_DIR = "C:\LLM\models\chat_template.jinja"

if (-not (Test-Path $SERVER_BIN)) { Write-Error "Missing: $SERVER_BIN"; exit 1 }
if (-not (Test-Path $MODEL_PATH)) { Write-Error "Missing: $MODEL_PATH"; exit 1 }
if (-not (Test-Path $TEMPLATE_DIR)) { Write-Error "Missing: $TEMPLATE_DIR"; exit 1 }

# ==============================================================================
# 3. 96k In-VRAM Coding Arguments (Low System RAM)
# ==============================================================================
$serverArgs = @(
    "-m", $MODEL_PATH,
    "--alias", "qwen3.8-27b-96k",
    "--host", "127.0.0.1",
    "--port", "8085",
    "--slots",
    "-c", "98304",          # 96k context
    "-np", "1",
    "-dev", "ROCm0",
    "-ngl", "99",
    "-fa", "on",
    "-fit", "off",
    "--load-mode", "none",  # Keeps 12.6 GB model out of your 24 GB System RAM
    "-ctxcp", "2",

    # Asymmetric KV Cache (8-bit Keys for code precision, 4-bit Values for VRAM savings)
    "-ctk", "q8_0",
    "-ctv", "q4_0",
    "-ctkd", "q8_0",
    "-ctvd", "q4_0",

    # Confidence-Gated MTP + N-Gram Speculative Decoding
    "--spec-type", "draft-mtp,ngram-mod",
    "--spec-draft-p-min", "0.60",
    "--spec-ngram-mod-n-max", "16",
    "--spec-ngram-mod-n-min", "12",
    "--spec-ngram-mod-n-match", "24",
    "--spec-draft-sampling", "probabilistic",
    "--no-context-shift",

    # Templating & Thinking (keeps reasoning blocks intact across Copilot turns)
    "--jinja",
    "--chat-template-file", $TEMPLATE_DIR,
    "--reasoning-format", "deepseek",
    "--reasoning-preserve",
    "--cors-origins", "localhost",

    # Qwen 3.8 Coding Sampling Profile
    "--temp", "0.8",
    "--top-p", "0.95",
    "--top-k", "20",
    "--min-p", "0.0",
    "--presence-penalty", "1.0",
    "--repeat-penalty", "1.00",

    # Lean Compute Scratch Buffer (saves ~300 MB VRAM so 96k fits in 16 GB)
    "-b", "1024",
    "-ub", "256"
)

Write-Host "Starting Qwen 3.8 27B ASCII-Condensed [96k In-VRAM | Low-RAM]..." -ForegroundColor Green
& $SERVER_BIN @serverArgs
