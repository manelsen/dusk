use Test;

my $library = %*ENV<DUSK_DAVE_LIB> // 'ext/libdave/libdave.so';
unless $library.IO.e {
    skip 'libdave is not available', 4;
    done-testing;
}

use Dusk::Voice::Dave::Native;

my $provider = Dusk::Voice::Dave::NativeProvider.new(user-id => '123456789');

ok $provider.supported, 'the native provider reports DAVE support';
ok $provider.max-protocol-version >= 1, 'libdave reports a usable protocol version';
my $package = $provider.key-package($provider.max-protocol-version);
ok $package.elems > 100, 'libdave produces a marshalled MLS key package';
isa-ok $package, Buf, 'the key package is a byte buffer';

done-testing;
