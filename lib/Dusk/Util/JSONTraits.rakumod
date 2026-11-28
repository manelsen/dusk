use v6.d;

unit module Dusk::Util::JSONTraits;

#| Makes an enum value stringify as its numeric value. Models store enum
#| values for named types, but the historic accessors are integers and tests
#| (and user code) compare them with `is`. The mixin keeps both views.
role NumericEnumString is export {
    method Str(--> Str) { self.Int.Str }
}

#| Converts a Discord JSON key (snake_case) to a Raku attribute name (kebab-case).
sub json-key(Str $k --> Str) {
    state %key-cache;
    %key-cache{$k} //= do {
        my $temp = $k;
        $temp ~~ tr/_/-/;
        $temp;
    };
}

#| Returns the public attribute names declared by a model class.
sub model-attributes($model --> Set) {
    state %attribute-cache;
    my $class = $model.^name;
    %attribute-cache{$class} //= $model.^attributes.map({ .name.substr(2) }).Set;
}

#| Maps a Discord JSON Hash (snake_case) to a Raku-friendly Hash (kebab-case).
#| Only maps keys that exist in the original data. When :model is given, keys
#| without a matching attribute are collected under "extra" instead of being
#| silently discarded; null values for such keys are recorded as well.
sub jmap(Hash $data, :$model) is export {
    my %mapped;
    my %extra;

    my $attributes = $model.^name eq 'Any' ?? Nil !! model-attributes($model);

    for $data.kv -> $k, $v {
        my $new-k = json-key($k);

        if $attributes.defined && !$attributes{$new-k} {
            %extra{$new-k} = $v<>;
            next;
        }

        next unless $v.defined;

        if $new-k eq 'color' && $v ~~ Str && $v ~~ /:i ^ <[0..9a..f]>+ $/ {
            %mapped{$new-k} := :16($v);
        } else {
            %mapped{$new-k} := $v<>;
        }
    }

    %mapped<extra> = %extra if $attributes.defined && %extra.elems;
    return %mapped;
}
