FROM nousresearch/hermes-agent:v0.23.4@sha256:ef0650d523ee1b5ab32c779acabc446d9936869a9932591553688a62bcf0c42f

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# Combine all configuration into a single RUN layer to minimize image size
RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    gnupg \
  # --- GitHub CLI Setup ---
  && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
  | gpg --dearmor | tee /usr/share/keyrings/githubcli-archive-keyring.gpg > /dev/null \
  && echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://apt.github.com/ /" \
  | tee /etc/apt/sources.list.d/github-cli.list \
  # --- Final Installation ---
  && apt-get update \
  && apt-get upgrade -y \
  && apt-get install -y --no-install-recommends gh \
  && uv_bin=(/opt/hermes/tools/uv-*/uv) \
  && "${uv_bin[0]}" pip install --python /opt/hermes/.venv/bin/python --no-cache-dir hermes-vault-secret-source \
  && hermes plugins enable hermes-hashicorp-vault \
  && rm -rf /var/lib/apt/lists/* \
  && rm -rf /tmp/*
