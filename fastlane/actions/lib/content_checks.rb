module TemplateLanes
  # The template's coverage gate, translation and AGENTS.md checks, run by the tests lane from the template and
  # component library checkouts at the versions the app pins. SwiftPM clones both packages into the lane's
  # SourcePackages folder; an app that points a package at a local path names that folder in APP_SETTINGS instead.
  module ContentChecks
    TEMPLATE = "ios-app-template".freeze
    COMPONENTS = "ios-components".freeze

    module_function

    # The checkout of the package repository `name`: `explicit` (from the repository root) when the app sets one,
    # otherwise SwiftPM's clone under `packages_dir`. `marker` is a path the checkout must hold.
    def locate(name, setting:, explicit:, root:, packages_dir:, marker:)
      folder = explicit ? File.expand_path(explicit, root) : File.join(packages_dir, "checkouts", name)
      return folder if File.exist?(File.join(folder, marker))

      if explicit
        raise ArgumentError, "#{setting} is #{explicit.inspect}, and #{folder} has no #{marker}"
      end

      raise ArgumentError, "No #{name} checkout with #{marker} in #{File.join(packages_dir, 'checkouts')}. Resolve the packages first, or set #{setting} in APP_SETTINGS when the package is a local path."
    end

    # The three checks, run from the app's repository root: the app's coverage.json over `result_bundle`, then the
    # translations and the AGENTS.md blocks.
    def commands(template_dir, components_dir, result_bundle:)
      scripts = File.join(template_dir, "scripts")
      [
        ["python3", File.join(scripts, "coverage_gate.py"), result_bundle, "--config", "coverage.json"],
        ["python3", File.join(scripts, "localization.py"), "check"],
        [
          "python3", File.join(scripts, "agents_check.py"), "check",
          "--blocks", File.join(template_dir, "agents"), "--blocks", File.join(components_dir, "agents"), "AGENTS.md"
        ]
      ]
    end
  end
end
