let
  alexghrKeys = (import ../alexghr.keys.nix).ssh;
  tripHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKyf9c+3WI1bIG0w1o83UCSE4lbhpUEqahjZUPTJKgoL";
  palpatineHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICpV8CNp//6m5XzzdxV7p9kTHnQi3hR5Yp9UVPL821CH";
  # Add mackey's /etc/ssh/ssh_host_ed25519_key.pub before encrypting attic-netrc.age.
  mackeyHostKeys = [];
in {
  "attic-netrc.age".publicKeys =
    alexghrKeys ++ [tripHostKey palpatineHostKey] ++ mackeyHostKeys;
}
