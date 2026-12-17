{
  network = {
    approval_backends.wofi = {
      type = "webhook";
      url = "unix://@APPROVAL_SOCK@";
      timeout_secs = 60;
    };
    approval_defaults.backend = "wofi";
    allow_domain = [ "*" ];
  };
}
