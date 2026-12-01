Feature: pkg, the package tool: resolve, install, list and verify, watched while it works
  pkg is a compiled PatLang program (docs/plans/package-manager.md, P3). Its
  install and resolve run the installer (packages/installer) on a thread of
  their own while it answers status and quit signals, announced for
  discovery, so a slow fetch can be watched and stopped. Each scenario
  publishes two small packages with pkg itself, as a publisher would, pins
  them in a consumer's profile, and works in a project of its own.

  Background:
    Given pkg built, and sources holding deflate 0.2.0, and zip 0.2.0 depending on deflate, each released with pkg by a group of its own
    And a consumer's profile pinning both genesis hashes with pkg pin, and an empty project

  Scenario: pkg resolve prints the plan and changes nothing
    When pkg resolves zip from the sources
    Then it prints "install deflate 0.2.0 epoch 0 pin given" then "install zip 0.2.0 epoch 0 pin given", exiting 0
    And the project holds no packages/ and no trust.lock

  Scenario: pkg install installs zip and deflate, and pkg list and pkg resolve then say so
    When pkg installs zip from the sources
    Then it prints "installed deflate 0.2.0 epoch 0 pin given" then "installed zip 0.2.0 epoch 0 pin given", exiting 0
    When pkg lists the project
    Then it prints "deflate 0.2.0 locked" then "zip 0.2.0 locked", exiting 0
    When pkg resolves zip from the sources
    Then it prints "installed already deflate 0.2.0" then "installed already zip 0.2.0", exiting 0

  Scenario: pkg list of an empty project
    When pkg lists the project
    Then it prints "nothing installed", exiting 0

  Scenario: pkg verify checks an installed package, and refuses one changed where it is installed
    When pkg installs zip from the sources
    And pkg verifies the installed zip
    Then it prints "verified zip 0.2.0 epoch 0 signers 1 pin given", exiting 0
    When the installed zip's file is changed
    And pkg verifies the installed zip
    Then it prints a refusal naming zip.patlang, exiting 1

  Scenario: the repository's text_structure, installed with its shipped pins, is included where it is installed
    When pkg installs text_structure from the repository's packages, with a profile of its own and the shipped pins
    Then it exits 0, and a program in the project including packages/text_structure/goals.patlang runs, printing "included"

  Scenario: a status query answers while pkg fetches, and quit is answered
    Given an https source on this machine whose server takes the connection and says nothing until told
    When pkg starts installing zip from it, announced under a name of its own, writing its progress to a file
    Then a status query finds it fetching that source, as source 1 of 1
    And a quit is answered "stopping"
    When the server closes the connection
    Then pkg refuses the source, exiting 1, its progress file names the fetch, and the project holds no packages
