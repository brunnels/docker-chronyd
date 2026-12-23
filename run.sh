#!/bin/bash

# grab global variables
source vars

DOCKER=$(which docker)

# function to check if container is running
function check_container() {
  $DOCKER ps --filter "name=${CONTAINER_NAME}" --format "{{.ID}}"
}

# function to start new docker container
function start_container() {
  for DEVICE in "${GPS_PTP_DEVICE}" "${GPS_PPS_DEVICE}"; do
    if [ -e "${DEVICE}" ]; then
      echo "Clock device found: ${DEVICE}, passing through..."
      DOCKER_OPTS="${DOCKER_OPTS} --device=${DEVICE}"
    else
      echo "Clock device not found: ${DEVICE}"
    fi
  done
  if [ "${ENABLE_SYSCLK:-false}" = true ]; then
    echo "SYSCLK requested, adding SYS_TIME capability..."
    DOCKER_OPTS="${DOCKER_OPTS} --cap-add=SYS_TIME"
  fi
  $DOCKER run --name=${CONTAINER_NAME}                             \
              --detach=true                                        \
              --restart=always                                     \
              --publish=123:123/udp                                \
              --cap-add CAP_NET_BIND_SERVICE                       \
              --env=NTP_SERVERS=${NTP_SERVERS}                     \
              --env=ENABLE_NTS=${ENABLE_NTS}                       \
              --env=ENABLE_SYSCLK=${ENABLE_SYSCLK}                 \
              --env=GPS_PTP_DEVICE=${GPS_PTP_DEVICE}               \
              --env=GPS_PPS_DEVICE=${GPS_PPS_DEVICE}               \
              --env=NOCLIENTLOG=${NOCLIENTLOG}                     \
              --env=LOG_LEVEL=${LOG_LEVEL}                         \
              --read-only=true                                     \
              --tmpfs=/etc/chrony:rw,mode=1750,uid=100,gid=101     \
              --tmpfs=/run/chrony:rw,mode=1750,uid=100,gid=101     \
              --tmpfs=/var/lib/chrony:rw,mode=1750,uid=100,gid=101 \
              ${DOCKER_OPTS}                                       \
              ${IMAGE_NAME}:latest > /dev/null
}

# check if docker container with same name is already running.
if [ "$(check_container)" != "" ]; then
  # container found...
  # 1) rename existing container
  $DOCKER rename ${CONTAINER_NAME} "${CONTAINER_NAME}_orig" > /dev/null 2>&1
  # 2) stop exiting container
  $DOCKER stop "${CONTAINER_NAME}_orig" > /dev/null 2>&1
  # 3) start new container
  start_container
  # 4) remover existing container
  if [ "$(check_container)" != "" ]; then
    $DOCKER rm "${CONTAINER_NAME}_orig" > /dev/null 2>&1
  fi

  # finally, lets clean up old docker images
  $DOCKER rmi $($DOCKER images -q ${IMAGE_NAME}) > /dev/null 2>&1

# no docker container found. start a new one.
else
  start_container
fi
