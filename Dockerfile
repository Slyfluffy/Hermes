FROM nousresearch/hermes-agent:v1.0.0@sha256:0e964bd756f03328d591d12e5457259fdc494f014defc800dfe36798f9d392a8

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# Install the base apt prerequisites, then non-apt repo tools
RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    gnupg \
  && apt-get clean \
  && rm -rf /var/lib/apt/lists/* \
  && ARCH="$(dpkg --print-architecture)" \
  && TMP="$(mktemp -d)" \
  && cd "$TMP" \
  # --- hadolint install ---
  && curl -fsSL https://github.com/hadolint/hadolint/releases/download/v2.15.1/checksums.sha256 -o checksums.sha256 \
  && case "${ARCH}" in \
    amd64) HADOLINT_BIN="hadolint-linux-x86_64" ;; \
    arm64) HADOLINT_BIN="hadolint-linux-arm64" ;; \
    *) echo "Unsupported architecture: ${ARCH}" >&2; exit 1 ;; \
  esac \
  && grep -E "^[a-f0-9]{64} +\\*${HADOLINT_BIN}$" checksums.sha256 > hadolint.sha256 \
  && curl -fsSL "https://github.com/hadolint/hadolint/releases/download/v2.15.1/${HADOLINT_BIN}" -o "${HADOLINT_BIN}" \
  && sha256sum -c hadolint.sha256 \
  && install -m 0755 "${HADOLINT_BIN}" /usr/local/bin/hadolint \
  # --- dockerfmt install ---
  && case "${ARCH}" in \
    amd64) DF_TGZ="dockerfmt-v1.0.0-linux-amd64.tar.gz"; DF_SHA256="da0cd8bbb3f1b6cdbe0bc16d4e762ffb2351a69eb259d84a7ddc35bcf156e1f7" ;; \
    arm64) DF_TGZ="dockerfmt-v1.0.0-linux-arm64.tar.gz"; DF_SHA256="fb361d10597b998766c72db47c4a70350832860571bb772a8b8cfc780377b7c9" ;; \
    *) echo "Unsupported architecture: ${ARCH}" >&2; exit 1 ;; \
  esac \
  && curl -fsSL "https://github.com/reteps/dockerfmt/releases/download/v1.0.0/${DF_TGZ}" -o "${DF_TGZ}" \
  && echo "${DF_SHA256}  ${DF_TGZ}" > dockerfmt.sha256 \
  && sha256sum -c dockerfmt.sha256 \
  && tar xzf "${DF_TGZ}" \
  && install -m 0755 dockerfmt /usr/local/bin/dockerfmt \
  # --- kubeconform install ---
  && curl -fsSL "https://github.com/yannh/kubeconform/releases/download/v0.8.0/CHECKSUMS" -o CHECKSUMS \
  && case "${ARCH}" in \
    amd64) KC_TGZ="kubeconform-linux-amd64.tar.gz" ;; \
    arm64) KC_TGZ="kubeconform-linux-arm64.tar.gz" ;; \
    *) echo "Unsupported architecture: ${ARCH}" >&2; exit 1 ;; \
  esac \
  && grep -E "^[a-f0-9]{64} +${KC_TGZ}$" CHECKSUMS > kubeconform.sha256 \
  && curl -fsSL "https://github.com/yannh/kubeconform/releases/download/v0.8.0/${KC_TGZ}" -o "${KC_TGZ}" \
  && sha256sum -c kubeconform.sha256 \
  && tar xzf "${KC_TGZ}" \
  && install -m 0755 kubeconform /usr/local/bin/kubeconform \
  # --- openshell install ---
  && curl -fsSL "https://github.com/NVIDIA/OpenShell/releases/download/v0.1.12/openshell-checksums-sha256.txt" -o openshell-checksums-sha256.txt \
  && case "${ARCH}" in \
    amd64) OS_TGZ="openshell-x86_64-unknown-linux-musl.tar.gz" ;; \
    arm64) OS_TGZ="openshell-aarch64-unknown-linux-musl.tar.gz" ;; \
    *) echo "Unsupported architecture: ${ARCH}" >&2; exit 1 ;; \
  esac \
  && grep -E "^[a-f0-9]{64} +${OS_TGZ}$" openshell-checksums-sha256.txt > openshell.sha256 \
  && curl -fsSL "https://github.com/NVIDIA/OpenShell/releases/download/v0.1.12/${OS_TGZ}" -o "${OS_TGZ}" \
  && sha256sum -c openshell.sha256 \
  && tar xzf "${OS_TGZ}" \
  && install -m 0755 openshell /usr/local/bin/openshell \
  && cd / \
  && rm -rf "$TMP"

# Add the Helm APT repository to the sources list
COPY ./helm-stable-debian.sources /etc/apt/sources.list.d/

# Add the GitHub CLI, Helm, Docker, and Kubernetes APT repositories, then install the tools we need
RUN install -d -m 0755 /etc/apt/keyrings \
  # --- GitHub CLI Setup ---
  && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
    -o /etc/apt/keyrings/githubcli-archive-keyring.gpg \
  && chmod 0644 /etc/apt/keyrings/githubcli-archive-keyring.gpg \
  && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
  | tee /etc/apt/sources.list.d/github-cli.list > /dev/null \
  # --- Helm Setup ---
  && HELM_BUILDKITE_APT_KEY_ID="DDF78C3E6EBB2D2CC223C95C62BA89D07698DBC6" \
  && curl -fsSL https://packages.buildkite.com/helm-linux/helm-debian/gpgkey > "${TMPDIR:-/tmp}/helm.asc" \
  # Ensure that the key ID matches to prevent a repository compromise from establishing an attacker controlled key
  && GNUPGHOME="$(mktemp -d)" \
  && export GNUPGHOME \
  && if [ "$(gpg --import --import-options=show-only --with-colons "${TMPDIR:-/tmp}/helm.asc" \
    | awk -F: '$1 == "fpr" {print $10}' | head -n 1)" != "${HELM_BUILDKITE_APT_KEY_ID}" ]; then \
    echo "ERROR: Unexpected Helm APT key ID: potential key compromise"; \
    exit 1; \
  fi \
  && rm -rf "${GNUPGHOME}" \
  && unset GNUPGHOME \
  && install -m 0644 -Dt /etc/apt/keyrings/ "${TMPDIR:-/tmp}/helm.asc" \
  # --- Docker Compose Setup ---
  && . /etc/os-release \
  && DOCKER_DISTRO="${ID}" \
  && DOCKER_CODENAME="${UBUNTU_CODENAME:-${VERSION_CODENAME}}" \
  && curl -fsSL "https://download.docker.com/linux/${DOCKER_DISTRO}/gpg" \
  | gpg --dearmor -o /etc/apt/keyrings/docker.gpg \
  && chmod 0644 /etc/apt/keyrings/docker.gpg \
  && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/${DOCKER_DISTRO} ${DOCKER_CODENAME} stable" \
  | tee /etc/apt/sources.list.d/docker.list > /dev/null \
  # --- Kubernetes (kubectl) Setup ---
  && curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.37/deb/Release.key \
  | gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg \
  && chmod 0644 /etc/apt/keyrings/kubernetes-apt-keyring.gpg \
  && echo "deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.37/deb/ /" \
  | tee /etc/apt/sources.list.d/kubernetes.list > /dev/null \
  # --- Final Installation ---
  && apt-get update \
  && apt-get upgrade -y \
  && apt-get install -y --no-install-recommends \
    docker-compose-plugin \
    gh \
    helm \
    kubectl \
    shellcheck \
    shfmt \
    yamllint \
  && uv_bin=(/opt/hermes/tools/uv-*/uv) \
  && "${uv_bin[0]}" pip install --python /opt/hermes/.venv/bin/python --no-cache-dir openshell==0.1.12 \
  && apt-get clean \
  && rm -rf /var/lib/apt/lists/* \
  && rm -rf /tmp/*
