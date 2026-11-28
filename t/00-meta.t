use Test;
use JSON::Fast;

my $meta = from-json 'META6.json'.IO.slurp;

sub rakumod-files($dir) {
    gather for $dir.dir -> $entry {
        if $entry.d {
            take $_ for rakumod-files($entry);
        }
        elsif $entry.extension eq 'rakumod' {
            take $entry;
        }
    }
}

my @modules = rakumod-files('lib'.IO).map({
    .Str.subst(/^lib\//, '').subst(/\.rakumod$/, '').split('/').join('::')
});

for @modules.sort -> $name {
    ok $meta<provides>{$name}:exists, "$name is declared in provides";
}

for $meta<provides>.kv -> $name, $path {
    ok $path.IO.e, "$name has a file at $path";
}

my $version = $meta<version>;
my $client-source = 'lib/Dusk/Rest/Client.rakumod'.IO.slurp;
ok $client-source ~~ /$version/, 'User-Agent uses the META6 version';
ok 'LICENSE'.IO.e, 'LICENSE exists';
ok $meta<test-depends>:exists, 'test-depends is declared';

done-testing;
