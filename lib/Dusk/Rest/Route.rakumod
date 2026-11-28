use v6.d;

unit class Dusk::Rest::Route;

has Str $.method is required;
has Str $.path   is required;
has %.body;
has $.payload;
has %.query;
has @.files;
has Any $.target-model;

#| Percent-encode one query key or value using UTF-8 bytes.
#| RFC 3986 unreserved characters are kept as-is; everything else is escaped.
sub url-encode(Str $value --> Str) {
    my $encoded = '';
    for $value.encode('utf-8').list -> $byte {
        if 0x41 <= $byte <= 0x5A      # A-Z
        || 0x61 <= $byte <= 0x7A      # a-z
        || 0x30 <= $byte <= 0x39      # 0-9
        || $byte == 0x2D              # -
        || $byte == 0x2E              # .
        || $byte == 0x5F              # _
        || $byte == 0x7E {            # ~
            $encoded ~= chr($byte);
        } else {
            $encoded ~= '%' ~ $byte.fmt('%02X');
        }
    }
    $encoded;
}

#| Normalize a query value for the wire. Booleans become "true"/"false".
sub query-value($value --> Str) {
    return $value ?? 'true' !! 'false' if $value ~~ Bool;
    return '' unless $value.defined;
    $value.Str;
}

#| Build the encoded query string, sorted by key for a stable result.
method query-string(--> Str) {
    return '' unless %!query.elems;
    %!query.keys.sort.map(-> $key {
        url-encode($key.Str) ~ '=' ~ url-encode(query-value(%!query{$key}))
    }).join('&');
}

method has-body() returns Bool {
    return %!body.elems > 0 || $!payload.defined || @!files.elems > 0;
}

#| JSON body sent to Discord. A payload wins over the named-argument hash so
#| endpoints can send top-level arrays such as command bulk overwrite.
method json-body() {
    $!payload.defined ?? $!payload !! %!body
}

method has-files() returns Bool {
    return @!files.elems > 0;
}
