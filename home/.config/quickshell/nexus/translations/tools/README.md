# Translation tools

Texts in QML are written as `Translation.tr("Hello, %1!").arg(name)`. The languages are the `*.json` files in the folder above this one; `en_US.json` is the base.

    ./manage-translations.sh status              # how many texts there are, and how many each language has
    ./manage-translations.sh update -l de_DE     # add what is missing in German, remove what is gone; asks first
    ./manage-translations.sh update              # the same for all languages
    ./manage-translations.sh clean               # remove texts that no program uses any more
    ./manage-translations.sh sync                # give every language the keys of en_US

A new language: `update -l` with its code, then `sync`. `--help` lists the options; `-y` answers every question with yes.
`clean` keeps a copy of each file it changes, so delete the copies before you commit.
