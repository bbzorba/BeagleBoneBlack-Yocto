FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
# one modern host key, kept on the data partition so that it survives updates
PACKAGECONFIG = "systemd-sshd-socket-mode hostkey-ed25519"
OPENSSH_HOST_KEY_DIR = "/data/ssh"
