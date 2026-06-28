class Litellm < Formula
  include Language::Python::Virtualenv

  desc "Library to easily interface with LLM API providers"
  homepage "https://litellm.ai"
  url "https://files.pythonhosted.org/packages/71/e1/ce008da0be1515b025f1b008d0664e3d2b2ffdbece2913d71baefc9887f4/litellm-1.89.4.tar.gz"
  sha256 "ab551a8d52cb703c738b4db7cb6f350c4bb2ff146f0d3cc3986fd879a1eecac5"
  license "MIT"

  depends_on "python@3.12"

  def install
    # Create venv WITH pip (bypass --without-pip default)
    system "python3.12", "-m", "venv", "--system-site-packages", libexec
    # pip resolves dependencies from PyPI using prebuilt wheels.
    # Homebrew dylib fixup may warn on Rust .so files but the formula works.
    system libexec/"bin/pip", "install", "--no-cache-dir", ".[proxy]"
    # Link entry-point scripts into the Cellar bin/ so opt_bin works
    bin.install_symlink Dir[libexec/"bin/litellm*"]

    # Create a wrapper script that checks required env vars before starting.
    # It sources #{etc}/litellm/env if present so users can set vars there.
    (bin/"litellm-wrapper").write <<~SHELL
      #!/bin/bash
      set -e

      ENV_FILE="#{etc}/litellm/env"
      if [ -f "$ENV_FILE" ]; then
        set -a
        source "$ENV_FILE"
        set +a
      fi

      MISSING=""
      if [ -z "${LITELLM_MASTER_KEY}" ]; then
        MISSING="${MISSING}  - LITELLM_MASTER_KEY (e.g. sk-1234)\\n"
      fi
      fi
      if [ -n "$MISSING" ]; then
        echo ""
        echo "ERROR: LiteLLM cannot start — the following environment variables are not set:"
        echo -e "$MISSING"
        echo ""
        echo "Set them in $ENV_FILE or your shell profile:"
        echo "  echo 'export LITELLM_MASTER_KEY=\"sk-1234\"' >> $ENV_FILE"
        exit 1
      fi

      exec #{opt_bin}/litellm --port 4000 "$@"
    SHELL
    chmod "+x", bin/"litellm-wrapper"
  end

  def post_install
    (etc/"litellm").mkpath

    # Create an env file template if it doesn't exist yet
    env_file = etc/"litellm/env"
    unless env_file.exist?
      env_file.write <<~SHELL
        # LiteLLM environment variables
        # Uncomment and fill in your values:
        # export LITELLM_MASTER_KEY="sk-1234"
      SHELL
    end
  end

  service do
    run [opt_bin/"litellm-wrapper", "--config", "#{etc}/litellm/config.yaml"]
    keep_alive true
    log_path var/"log/litellm.log"
    error_log_path var/"log/litellm.err.log"
  end

  test do
    assert_match "litellm", shell_output("#{bin}/litellm --help")
    assert_match "litellm-proxy", shell_output("#{bin}/litellm-proxy --help")
  end
end
