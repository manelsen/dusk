use v6.d;
use JSON::Fast;

unit class Dusk::Internal::Parser::Raku;

#| The Raku adapter uses JSON::Fast and calls from-json on the model.
method parse($data, :$model) {
    return Any unless $data;

    my $json = from-json($data);

    if $model !=== Any && $model !=== Mu && $model !=== Nil && $json {
        my $result;
        my $error;
        try {
            if $json ~~ Positional {
                $result = $json.map({ $model.from-json($_) }).List;
            } else {
                $result = $model.from-json($json);
            }
            CATCH { default { $error = $_ } }
        }
        die "Dusk::Error::ModelInstantiationError: { $error.message }" if $error;
        return $result;
    }

    return $json;
}
