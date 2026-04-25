FROM node:20-bookworm-slim

ENV PYTHON=/usr/bin/python3
ENV NODE_ENV=production
ENV NODE_OPTIONS="--no-node-snapshot"

RUN apt-get update && apt-get install -y \
    python3 g++ build-essential libsqlite3-dev curl unzip \
    && rm -rf /var/lib/apt/lists/*

ARG TERRAFORM_VERSION=1.7.5
RUN curl -fsSLo /tmp/terraform.zip \
    "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_amd64.zip" \
    && unzip /tmp/terraform.zip -d /usr/local/bin/ \
    && rm /tmp/terraform.zip

RUN mkdir -p /app && chown node:node /app
USER node
WORKDIR /app

COPY --chown=node:node backstage/.yarn ./.yarn
COPY --chown=node:node backstage/.yarnrc.yml backstage/yarn.lock backstage/package.json ./
COPY --chown=node:node backstage/packages/backend/dist/skeleton.tar.gz ./
RUN tar xzf skeleton.tar.gz && rm skeleton.tar.gz

RUN node .yarn/releases/yarn-4.4.1.cjs workspaces focus --all --production

COPY --chown=node:node backstage/packages/backend/dist/bundle.tar.gz \
     backstage/app-config.yaml \
     backstage/app-config.production.yaml \
     ./
RUN tar xzf bundle.tar.gz && rm bundle.tar.gz

COPY --chown=node:node terraform/modules ./terraform/modules
COPY --chown=node:node templates ./templates

EXPOSE 7007

CMD ["node", "packages/backend", \
     "--config", "app-config.yaml", \
     "--config", "app-config.production.yaml"]
