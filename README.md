# CEWebS AMan

The administration manager: websites subscribe to services here, and the configuration of the services and the
engine is changed here.

```sh
cewebs-aman new aman                 # scaffold a server
aman/aman start                      # port 9021
cewebs-aman service aman didaktiki   # offer the service in the directory didaktiki
cewebs-aman addkey aman              # partner key for a new website
```

See the README of `cewebs-transformationengine` for how all parts of CEWebS work together.

## License

GPL-3.0-or-later, see LICENSE.GPL.
