BUILD_HOME="$(cat /home/buildhome.dat)"
"${BUILD_HOME}/services/git/PublishRelease.sh" \
  "test" \
  "v1.0.0" \
  "/var/tmp/wintersys-snapshots/ws-gb-lon-test-build-0-XhkW-init-1.qcow2"
