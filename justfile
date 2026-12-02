install: uninstall
  mix do archive.build + archive.install --force

uninstall:
  mix do archive.uninstall libdev --force
