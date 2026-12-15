module TemplateLanes
  # The checks that stop an upload before the long build, each naming what is wrong.
  module Checks
    CONNECT_SECRETS = %w[APP_STORE_CONNECT_API_KEY_ID APP_STORE_CONNECT_API_ISSUER_ID APP_STORE_CONNECT_API_KEY_P8].freeze
    SIGNING_SECRETS = %w[IOS_DISTRIBUTION_CERT_P12].freeze
    SENTRY_SECRETS = %w[SENTRY_AUTH_TOKEN SENTRY_ORG SENTRY_PROJECT].freeze
    PLACEHOLDER = /REPLACE_WITH_\w*/.freeze
    UNEXPANDED = /\$[({][^)}]*[)}]?/.freeze
    SCHEME_ONLY = /\A[A-Za-z][A-Za-z0-9+.-]*:\z/.freeze

    module_function

    # Problems with the values a Release build must have, read from its resolved build settings. The rule is
    # ConfigKit's, which the app applies at launch: after trimming, a value is a placeholder when it is empty, holds
    # REPLACE_WITH_, or holds a $( or ${ that nothing expanded. A value that is only a URL scheme, such as `https:`,
    # is a URL an unescaped `//` cut short, since `//` starts a comment in an xcconfig.
    def release_value_problems(settings, required)
      required.map do |name|
        value = settings[name].to_s.strip
        if value.empty?
          "#{name} is empty"
        elsif (placeholder = value[PLACEHOLDER])
          "#{name} is still the placeholder #{placeholder}"
        elsif (reference = value[UNEXPANDED])
          "#{name} has #{reference}, which nothing expanded"
        elsif value =~ SCHEME_ONLY
          "#{name} is \"#{value}\", a URL cut short by an unescaped // (write it as /$()/ in the xcconfig)"
        end
      end.compact
    end

    def missing(env, names)
      names.select { |name| env[name].to_s.strip.empty? }
    end

    # A build with a Sentry DSN never ships without its dSYMs, so the upload's credentials must be there first.
    def missing_for_sentry(dsn, env)
      dsn.to_s.strip.empty? ? [] : missing(env, SENTRY_SECRETS)
    end
  end
end
