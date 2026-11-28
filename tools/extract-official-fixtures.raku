use v6.d;
use JSON::Fast;

sub MAIN(Str $docs-dir, Str $out-dir = 't/fixtures/official') {
    my $resources = "$docs-dir/developers/resources";
    die "Directory not found: $resources" unless $resources.IO.d;

    $out-dir.IO.mkdir;

    my @manifest;
    for $resources.IO.dir.grep({ .extension eq 'mdx' }).sort -> $file {
        my $stem = $file.basename.subst(/\.mdx$/, '');
        my $count = 0;

        my $in-block = False;
        my @buffer;
        my $start-line = 0;
        my $line-no = 0;

        for $file.lines -> $line {
            $line-no++;
            unless $in-block {
                if $line.trim eq '```json' {
                    $in-block = True;
                    $start-line = $line-no;
                    @buffer = ();
                }
                next;
            }

            if $line.trim eq '```' {
                $in-block = False;
                my $text = @buffer.join("\n");
                my $parsed = try from-json($text);
                if $parsed.defined {
                    $count++;
                    my $name = sprintf('%s-%02d.json', $stem, $count);
                    "$out-dir/$name".IO.spurt($text ~ "\n");
                    @manifest.push({
                        name   => $name,
                        source => "developers/resources/{$file.basename}",
                        line   => $start-line,
                    });
                }
                next;
            }

            @buffer.push($line);
        }
    }

    "$out-dir/_manifest.json".IO.spurt(to-json(@manifest) ~ "\n");
    say "Extracted {@manifest.elems} JSON fixtures into $out-dir";
}
