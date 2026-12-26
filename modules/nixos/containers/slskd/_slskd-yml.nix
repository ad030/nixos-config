# put stuff that cannot be configured in env variables in this file

{
  domain,
  ntfyToken,
  ...
}:
# yaml is a superset of json according to nix documentation
# so just generate a json file and be done with it
# https://noogle.dev/f/lib/generators/toYAML/
builtins.toJSON {
  transfers = {
    groups = {
      # throttle leechers
      # https://www.reddit.com/r/Soulseek/comments/1xnitxf/comment/19s6qt1xxb63l
      leechers = {
        thresholds = {
          files = 1;
          directories = 1;
        };
        upload = {
          priority = 999;
          strategy = "roundrobin";
          slots = 1;
          speed_limit = 50;
        };
      };
    };
  };
  # need to do this in order to set up webhooks declaratively
  integrations = {
    webhooks = {
      message_webhook = {
        on = [
          "PrivateMessageReceived"
        ];
        call = {
          url = "https://ntfy.${domain}/slskd-message";
          headers = [
            {
              name = "Authorization";
              value = "Bearer ${ntfyToken}";
            }
            {
              name = "Title";
              value = "slskd: New message";
            }
            {
              name = "Priority";
              value = "default";
            }
          ];
        };
      };
    };
  };
}
