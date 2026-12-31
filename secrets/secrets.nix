let
  alexghrKeys = (import ../alexghr.keys.nix).ssh;
  tripHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKyf9c+3WI1bIG0w1o83UCSE4lbhpUEqahjZUPTJKgoL";
  palpatineHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICpV8CNp//6m5XzzdxV7p9kTHnQi3hR5Yp9UVPL821CH";
  mackeyHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGMGuXCcUtBZmwfNVX99zG01uqnaXJFndNwePt3uMGLi";
in {
  "attic-netrc.age".publicKeys =
    alexghrKeys ++ [tripHostKey palpatineHostKey mackeyHostKey];
}
