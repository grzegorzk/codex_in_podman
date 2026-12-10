#!/usr/bin/env make
SHELL=/bin/bash

DOCKER=podman

NO_NETWORK=
NETWORK=$$([ -n "${NO_NETWORK}" ] && echo "none" || echo "host")

CODEX_IMAGE=codex_arch
CODEX_CONTAINER=codex_arch
UUID=$(shell id -u)
GUID=$(shell id -g)
UNAME=$(shell whoami)

ARCH_BASE_IMAGE=techgk/arch:latest

WITH_USERNS=$$(eval [ "podman" == "${DOCKER}" ] && echo "--userns=keep-id")
WITH_CLIPBOARD=$(if $(shell test -S "${XDG_RUNTIME_DIR}/${WAYLAND_DISPLAY}" && echo yes),\
	--env XDG_RUNTIME_DIR=/home/${UNAME}/.wayland \
	--env WAYLAND_DISPLAY=wayland-0 \
	-v "${XDG_RUNTIME_DIR}/${WAYLAND_DISPLAY}:/home/${UNAME}/.wayland/wayland-0")

MAKERC=.makerc
include ${MAKERC}

list:
	@ $(MAKE) -pRrq -f Makefile : 2>/dev/null \
		| grep -e "^[^[:blank:]]*:$$\|#.*recipe to execute" \
		| grep -B 1 "recipe to execute" \
		| grep -e "^[^#]*:$$" \
		| sed -e "s/\(.*\):/\1/g" \
		| sort

build:
	@ ${DOCKER} build \
		--net=pasta:-4 \
		--build-arg USER_ID=${UUID} \
		--build-arg GROUP_ID=${GUID} \
		--build-arg USER_NAME=${UNAME} \
		--build-arg ARCH_BASE_IMAGE=${ARCH_BASE_IMAGE} \
		-t ${CODEX_IMAGE} .;

unexport HOST_PATH_TO_PROJECT CONTAINER_PATH_TO_MOUNT_PROJECT
run: export project_dir := $(value HOST_PATH_TO_PROJECT)
run: export mount_dir := $(value CONTAINER_PATH_TO_MOUNT_PROJECT)
run:
	@ : "$${project_dir:?Please provide HOST_PATH_TO_PROJECT}"; \
	[[ -d $$project_dir ]] || { echo "Invalid project directory: $$project_dir" >&2; exit 2; }; \
	: "$${mount_dir:=$$project_dir}"; \
	[[ $$project_dir != *:* && $$mount_dir != *:* ]] || { echo "Volume paths cannot contain a colon: $$project_dir -> $$mount_dir" >&2; exit 2; }; \
	extra_mounts=(); \
	count=$${EXTRA_MOUNT_COUNT:-0}; \
	[[ $$count =~ ^(0|[1-9][0-9]*)$$ ]] || { echo 'Invalid EXTRA_MOUNT_COUNT' >&2; exit 2; }; \
	for ((i = 1; i <= count; i++)); do \
		key=EXTRA_MOUNT_$$i; \
		path=$${!key}; \
		[[ $$path == /* && -d $$path ]] || { echo "Invalid directory for $$key: $$path" >&2; exit 2; }; \
		[[ $$path != *:* ]] || { echo "Volume paths cannot contain a colon: $$path" >&2; exit 2; }; \
		extra_mounts+=(-v "$$path:$$path"); \
	done; \
	${DOCKER} run --rm -it \
		--shm-size 2g \
		--network ${NETWORK} \
		--name "${CODEX_CONTAINER}" \
		${WITH_USERNS} \
		${WITH_CLIPBOARD} \
		--security-opt label=type:container_runtime_t \
		-v "${CURDIR}"/docker_files/home/.cache:/home/${UNAME}/.cache \
		-v "${CURDIR}"/docker_files/home/.config:/home/${UNAME}/.config \
		-v "${CURDIR}"/docker_files/home/.codex:/home/${UNAME}/.codex \
		-v "$$project_dir:$$mount_dir" \
		"$${extra_mounts[@]}" \
		--workdir "$$mount_dir" \
		${CODEX_IMAGE}

logs:
	@ ${DOCKER} logs -f "${CODEX_CONTAINER}"

bash:
	@ ${DOCKER} exec -it "${CODEX_CONTAINER}" /bin/bash
