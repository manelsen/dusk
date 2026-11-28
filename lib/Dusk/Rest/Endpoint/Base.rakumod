use v6.d;
use Dusk::Rest::Route;
use Dusk::Model::Channel;
use Dusk::Model::Guild;
use Dusk::Model::Message;
use Dusk::Model::User;
use Dusk::Model::Role;
use Dusk::Model::Member;
use Dusk::Model::Emoji;
use Dusk::Model::Sticker;
use Dusk::Model::Invite;
use Dusk::Model::Webhook;
use Dusk::Model::AutoModRule;
use Dusk::Model::ScheduledEvent;
use Dusk::Model::StageInstance;
use Dusk::Model::Integration;
use Dusk::Model::Application;

unit role Dusk::Rest::Endpoint::Base;

# Query parameters that should lead the string, in the order the API
# documents them. Everything else follows in alphabetical order so the
# generated URL is stable across runs (Raku hashes are unordered).
my @QUERY-ORDER = <limit before after around user_id action_type>;

sub url-encode(Str $value --> Str) {
    return $value.encode('utf-8').map(-> $byte {
        my $char = $byte.chr;
        $char ~~ /^<[A..Za..z0..9._~\-]>$/ ?? $char !! '%' ~ $byte.fmt('%02X');
    }).join;
}

method query-value($value --> Str) {
    return 'true'  if $value === True;
    return 'false' if $value === False;
    return $value.Str;
}

#| Encode a query hash for a route path. Undefined values are dropped,
#| booleans render as true/false and keys/values are URL-encoded.
method build-query(%query --> Str) {
    my @keys = %query.keys.grep({ %query{$_}.defined });
    my @ordered = @QUERY-ORDER.grep({ $_ (elem) @keys });
    @ordered.append(@keys.grep({ $_ ∉ @QUERY-ORDER }).sort);
    return @ordered.map({
        url-encode($_) ~ '=' ~ url-encode(self.query-value(%query{$_}))
    }).join('&');
}

#| Resolve the C<:model> named argument of a list route. C<True> selects the
#| route's default model, C<False> disables hydration, and a model type object
#| is used as-is.
method list-model($model, $default) {
    return $default if $model === Any || $model === Nil;
    return $model ?? $default !! Any if $model ~~ Bool;
    return $model;
}

method route(Str $method, Str $path, :$target-model = Any, :%query = {}, :%body = {}) {
    my $encoded = self.build-query(%query);
    my $full-path = $encoded ?? "$path?$encoded" !! $path;

    return Dusk::Rest::Route.new(
        :$method,
        path => $full-path,
        :$target-model,
        body => %body
    );
}

#| Walk a cursor-paginated endpoint. C<&fetch> receives the query hash for a
#| page and returns that page (a list, or a Promise of one). Paging stops when
#| the returned page is shorter than C<:limit>, the page is empty, or the
#| cursor stops moving. C<:cursor> selects the parameter used for the next
#| page: C<before> for messages, C<after> for guild members.
method paginate(
    &fetch,
    Str :$cursor = 'before',
    Int :$limit = 100,
    :$before,
    :$after,
    Int :$max-pages = 0,
    Str :$id-key = 'id',
) {
    die "Unknown pagination cursor '$cursor'" unless $cursor eq 'before' | 'after';

    my $before-cursor = $before;
    my $after-cursor  = $after;
    my $pages = 0;

    gather {
        loop {
            last if $max-pages > 0 && $pages >= $max-pages;

            my %query = limit => $limit;
            if $cursor eq 'before' {
                %query<before> = $before-cursor if $before-cursor.defined;
            } else {
                %query<after> = $after-cursor if $after-cursor.defined;
            }

            my $result = &fetch(%query);
            $result = await $result if $result ~~ Promise;

            my @page = ($result ~~ Positional ?? $result.list !! ($result,)).grep({ $_.defined });
            last unless @page;

            .take for @page;
            $pages++;

            # The Discord docs guarantee a short page means the end.
            last if @page.elems < $limit;

            my $last = @page.tail;
            my $next = $last ~~ Associative ?? $last{$id-key} !! Nil;
            last unless $next.defined;

            my $current = $cursor eq 'before' ?? $before-cursor !! $after-cursor;
            last if $current.defined && $current eq $next;

            if $cursor eq 'before' {
                $before-cursor = $next;
            } else {
                $after-cursor = $next;
            }
        }
    }
}

#| Lazy iterator over channel messages, newest first.
method messages-iterator(&fetch, Int :$limit = 100, :$before, :$after, Int :$max-pages = 0) {
    return self.paginate(&fetch, :cursor<before>, :$limit, :$before, :$after, :$max-pages);
}

#| Lazy iterator over guild members.
method members-iterator(&fetch, Int :$limit = 100, :$before, :$after, Int :$max-pages = 0) {
    return self.paginate(&fetch, :cursor<after>, :$limit, :$before, :$after, :$max-pages);
}
