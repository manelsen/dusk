use Dusk::Util::JSONTraits;
use Dusk::Model::User;

unit class Dusk::Model::AuditLog is export;

has @.audit-log-entries;
has @.users;
has @.webhooks;
has @.integrations;
has @.threads;
has @.application-commands;

method new(*%args) { self.bless(|%args) }

method from-json($data) { self.new(|jmap($data)) }

submethod TWEAK(:$users) {
    if $users && $users ~~ Positional {
        @!users = $users.map({ $_ ~~ User ?? $_ !! User.from-json($_) });
    }
}
