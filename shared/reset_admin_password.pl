#!/usr/bin/perl
#
# Reset an EPrints user's password directly in the database.
#
# Run from inside the app container as the eprints user:
#
#   docker compose exec app su eprints -c \
#     "perl /var/shared/reset_admin_password.pl admin123 [username]"
#
# The password is hashed with EPrints' own routine, so it matches what the
# login page verifies against.
#
use strict;
use warnings;
use lib "/opt/eprints3/perl_lib";
use DBI;
use Digest::SHA qw(sha512 sha512_hex);
use EPrints::Utils;

my $password = shift @ARGV
    or die "Usage: perl reset_admin_password.pl <newpassword> [username]\n";
my $username = shift @ARGV || "admin";

my $dbname = $ENV{EP_DB_NAME} || "libuym_db";
my $dbhost = $ENV{DB_HOST}    || "db";
my $dbuser = $ENV{EP_DB_USER} || "eprints";
my $dbpass = $ENV{EP_DB_PASS} || "eprintsdb";

my $dbh = DBI->connect(
    "DBI:mysql:database=$dbname;host=$dbhost",
    $dbuser, $dbpass,
    { RaiseError => 1, PrintError => 0 }
) or die "Cannot connect to database: $DBI::errstr\n";

my $hash = EPrints::Utils::crypt( $password );

my $rows = $dbh->do(
    "UPDATE user SET password = ? WHERE username = ?",
    undef, $hash, $username
);
die "No user '$username' found in database\n" unless defined $rows && $rows > 0;

my ($check) = $dbh->selectrow_array(
    "SELECT password FROM user WHERE username = ?", undef, $username
);

print "Password updated for user '$username'.\n";
my $ok = EPrints::Utils::crypt_equals( $check, $password );
print $ok ? "Verification: OK - login should now work.\n"
          : "Verification: FAILED\n";

$dbh->disconnect;
