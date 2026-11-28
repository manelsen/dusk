# libdave

`libdave.so` is the C shared library from https://github.com/discord/libdave, built from the default branch on 2026-11-28. It provides the MLS group state and the AES-128-GCM media encryption used by the DAVE protocol. The library is MIT licensed; see `LICENSE`.

`Dusk::Voice::Dave::NativeProvider` loads this file by default. Set `DUSK_DAVE_LIB` to use another build.

Build a replacement from a checkout of `discord/libdave`:

```
cd cpp
git submodule update --init --recursive
./vcpkg/bootstrap-vcpkg.sh
make shared
cp build/libdave.so /path/to/Dusk/ext/libdave/
```
