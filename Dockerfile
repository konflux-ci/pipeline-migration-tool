FROM registry.access.redhat.com/ubi10/ubi-minimal@sha256:aebb7daff686a9f738ef94f0727a933de3280ecece334b0c235bbeffe8824332 AS ubi
FROM quay.io/konflux-ci/task-runner:4.0.0@sha256:ab7440e1101af1ff0418e16badede2f1590664d3189099030bf3f782371bd9da AS task-runner
FROM quay.io/konflux-ci/rust-builder:1.94.1@sha256:8e84d5507f664cd2d3c6dfa1ad5ac33c3fd13480d6571c4ec1b9c3d26a28f0bc AS rust-builder

FROM ubi AS base

USER 0
RUN microdnf install -y --nodocs --setopt=install_weak_deps=0 \
    jq \
    python3 \
    skopeo \
    && microdnf clean all && rm -rf /var/lib/dnf

FROM base AS build
WORKDIR /src

# Install build dependencies
RUN microdnf install -y --nodocs --setopt=install_weak_deps=0 \
    autoconf \
    gcc \
    gnupg2 \
    make \
    ncurses-devel \
    python3-pip \
    rpm-build \
    redhat-rpm-config

COPY --from=rust-builder /usr/local/share/rust /usr/local/share/rust
ENV PATH="/usr/local/share/rust/bin:${PATH}"

# Build bash from SRPM
COPY hack/build-bash-from-srpm.sh .
RUN ./build-bash-from-srpm.sh /usr/local/bin/bash

# Install Python dependencies
COPY requirements.txt .
COPY requirements-build.txt .
RUN python3 -m venv /venv && /venv/bin/pip install -r requirements.txt

COPY . .
RUN /venv/bin/pip install .

FROM base AS runtime

COPY --from=build /usr/local/bin/bash /usr/local/bin/bash
COPY --from=task-runner /usr/local/bin/yq /usr/bin/yq
COPY --from=build /venv /venv

RUN ln -s /venv/bin/pipeline-migration-tool /usr/local/bin/pipeline-migration-tool \
    && ln -s /venv/bin/pmt /usr/local/bin/pmt

LABEL maintainer="Red Hat"
LABEL io.k8s.display-name="pipeline-migration-tool"
LABEL io.openshift.tags="konflux, pipeline-migration-tool, cli"
LABEL summary="pipeline-migration-tool"
LABEL name="pipeline-migration-tool"
LABEL com.redhat.component="pipeline-migration-tool"

COPY LICENSE /licenses/

USER 1001

ENTRYPOINT [ "/usr/local/bin/pipeline-migration-tool" ]
