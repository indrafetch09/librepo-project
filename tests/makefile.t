#!/usr/bin/env perl
use strict;
use warnings;
use Test::More;
use FindBin qw($Bin);
use File::Spec;
use IPC::Open3;
use Symbol qw(gensym);

my $root = File::Spec->catdir($Bin, File::Spec->updir);
my $makefile = File::Spec->catfile($root, 'Makefile');

ok(-f $makefile, 'Makefile exists at repository root');

sub run_make {
	my (%opts) = @_;
	my @args = @{ $opts{args} || [] };
	my $stdin = defined $opts{stdin} ? $opts{stdin} : '';

	my $err = gensym;
	my $pid = open3(my $in, my $out, $err, 'make', '-C', $root, '--no-print-directory', @args);
	if (length $stdin) {
		print {$in} $stdin;
	}
	close $in;

	local $/;
	my $stdout = <$out> // '';
	my $stderr = <$err> // '';
	close $out;
	close $err;
	waitpid($pid, 0);
	my $exit = $? >> 8;

	return ($exit, $stdout, $stderr);
}

# Parse targets and .PHONY list directly from Makefile
open my $fh, '<', $makefile or die "Cannot read $makefile: $!";
my $content = do { local $/; <$fh> };
close $fh;

my @declared_targets = ($content =~ /^([a-zA-Z][a-zA-Z0-9_-]*):(?!=)/mg);
my ($phony_block) = ($content =~ /^\.PHONY:\s*((?:[^\n]*\\\n)*[^\n]*)/m);
$phony_block //= '';
$phony_block =~ s/\\\n/ /g;
my %phony = map { $_ => 1 } grep { length } split /\s+/, $phony_block;

# 1. Structure & .PHONY coverage
cmp_ok(scalar(@declared_targets), '>=', 20, 'Makefile defines expected targets');
my @missing_phony = grep { !$phony{$_} } @declared_targets;
is_deeply(\@missing_phony, [], 'Every declared target is listed in .PHONY');

# 2. Default goal and help output
{
	my ($rc_def, $out_def, $err_def) = run_make(args => []);
	is($rc_def, 0, 'Default make goal (help) exits 0');
	is($err_def, '', 'Default make goal writes no stderr');

	my ($rc_help, $out_help, $err_help) = run_make(args => ['help']);
	is($rc_help, 0, 'make help exits 0');
	is($out_def, $out_help, 'Default goal output matches make help');

	(my $plain_help = $out_help) =~ s/\e\[[0-9;]*m//g;
	for my $target (@declared_targets) {
		like($plain_help, qr/^\s+\Q$target\E\s+\S/m, "help output documents target '$target'");
	}
}

# 3. ENV=dev vs ENV=prod compose selection
{
	my ($rc_dev, $out_dev) = run_make(args => ['-n', 'ps']);
	is($rc_dev, 0, 'make -n ps (default dev) exits 0');
	like($out_dev, qr/^docker compose ps$/m, 'ENV=dev uses default docker compose');
	unlike($out_dev, qr/docker-compose\.prod\.yml/, 'ENV=dev does not reference prod compose file');

	my ($rc_prod, $out_prod) = run_make(args => ['-n', 'ENV=prod', 'ps']);
	is($rc_prod, 0, 'make -n ENV=prod ps exits 0');
	like($out_prod, qr/^docker compose -f docker-compose\.prod\.yml ps$/m, 'ENV=prod uses docker-compose.prod.yml');
}

# 4. Container lifecycle targets (dry-run & safe COMPOSE=echo stub)
{
	my %expected = (
		down    => qr/^docker compose down$/m,
		restart => qr/^docker compose restart app$/m,
		build   => qr/^docker compose build$/m,
		rebuild => qr/^docker compose build --no-cache$/m,
		logs    => qr/^docker compose logs -f app$/m,
		shell   => qr/^docker compose exec app bash$/m,
	);
	for my $t (sort keys %expected) {
		my ($rc, $out) = run_make(args => ['-n', $t]);
		is($rc, 0, "make -n $t exits 0");
		like($out, $expected{$t}, "make -n $t generates expected command");
	}

	my ($rc_svc, $out_svc) = run_make(args => ['-n', 'SERVICE=web', 'restart']);
	is($rc_svc, 0, 'make -n SERVICE=web restart exits 0');
	like($out_svc, qr/^docker compose restart web$/m, 'SERVICE override applies to restart');

	my ($rc_up_dev, $out_up_dev) = run_make(args => ['COMPOSE=echo', 'up']);
	is($rc_up_dev, 0, 'make COMPOSE=echo up (dev) exits 0');
	like($out_up_dev, qr/up -d --build/, 'up passes -d --build');
	like($out_up_dev, qr{http://localhost}, 'dev up prints localhost message');

	my ($rc_up_prod, $out_up_prod) = run_make(args => ['ENV=prod', 'COMPOSE=echo', 'up']);
	is($rc_up_prod, 0, 'make ENV=prod COMPOSE=echo up exits 0');
	like($out_up_prod, qr/up -d --build/, 'prod up passes -d --build');
	like($out_up_prod, qr/Production stack started/, 'prod up prints production message');

	my ($rc_wait, $out_wait) = run_make(args => ['COMPOSE=true', 'wait']);
	is($rc_wait, 0, 'make COMPOSE=true wait exits 0');
	like($out_wait, qr/EPrints is ready\./, 'wait reports readiness once epadmin test succeeds');
}

# 5. EPrints admin targets (run via su eprints, never root)
{
	my %eprints_cmds = (
		reload    => 'bin/epadmin reload libuym_archive',
		update    => 'bin/epadmin update libuym_archive',
		subjects  => 'bin/import_subjects --force libuym_archive',
		static    => 'bin/generate_static libuym_archive',
		views     => 'bin/generate_views libuym_archive',
		abstracts => 'bin/epadmin refresh_abstracts libuym_archive',
		citations => 'bin/epadmin refresh_citations libuym_archive',
		embargo   => 'bin/lift_embargos libuym_archive',
		test      => 'bin/epadmin test libuym_archive',
		indexer   => 'bin/indexer status',
		'dev-on'  => 'bin/epadmin set_developer_mode libuym_archive on',
		'dev-off' => 'bin/epadmin set_developer_mode libuym_archive off',
	);

	for my $t (sort keys %eprints_cmds) {
		my ($rc, $out) = run_make(args => ['-n', $t]);
		is($rc, 0, "make -n $t exits 0");
		like(
			$out,
			qr{docker compose exec -T app su eprints -c "cd /opt/eprints3 && \Q$eprints_cmds{$t}\E"},
			"make -n $t runs '$eprints_cmds{$t}' as eprints user"
		);
	}

	my ($rc_arc, $out_arc) = run_make(args => ['-n', 'ARCHIVE=custom_repo', 'test']);
	is($rc_arc, 0, 'make -n ARCHIVE=custom_repo test exits 0');
	like($out_arc, qr/bin\/epadmin test custom_repo/, 'ARCHIVE override propagates to EPrints command');

	my ($rc_apache, $out_apache) = run_make(args => ['-n', 'apache']);
	is($rc_apache, 0, 'make -n apache exits 0');
	like($out_apache, qr/bin\/generate_apacheconf --replace libuym_archive/, 'apache runs generate_apacheconf --replace');
	like($out_apache, qr/^docker compose restart app$/m, 'apache restarts app service');
}

# 6. Guarded & parameterized targets (pass, reset, db, backup)
{
	my ($rc_nopass, $out_nopass) = run_make(args => ['pass']);
	isnt($rc_nopass, 0, 'make pass without PASSWORD fails');
	like($out_nopass, qr/Usage: make pass PASSWORD=/, 'make pass without PASSWORD prints usage');

	my ($rc_pass, $out_pass) = run_make(args => ['COMPOSE=echo', 'pass', 'PASSWORD=s3cr3t']);
	is($rc_pass, 0, 'make pass with PASSWORD succeeds (stubbed)');
	like($out_pass, qr{reset_admin_password\.pl 's3cr3t' admin}, 'pass defaults EP_USER to admin');

	my ($rc_pass_u, $out_pass_u) = run_make(args => ['COMPOSE=echo', 'pass', 'PASSWORD=s3cr3t', 'EP_USER=staff1']);
	is($rc_pass_u, 0, 'make pass with custom EP_USER succeeds (stubbed)');
	like($out_pass_u, qr{reset_admin_password\.pl 's3cr3t' staff1}, 'pass honours EP_USER override');

	my ($rc_abort_n, $out_abort_n) = run_make(args => ['COMPOSE=echo', 'reset'], stdin => "n\n");
	isnt($rc_abort_n, 0, 'make reset aborts on "n"');
	like($out_abort_n, qr/Aborted\./, 'make reset prints Aborted. on "n"');
	unlike($out_abort_n, qr/down -v/, 'make reset does not call down -v when aborted');

	my ($rc_abort_empty, $out_abort_empty) = run_make(args => ['COMPOSE=echo', 'reset'], stdin => "\n");
	isnt($rc_abort_empty, 0, 'make reset aborts on empty input (default N)');
	unlike($out_abort_empty, qr/down -v/, 'make reset does not call down -v on empty input');

	my ($rc_reset_y, $out_reset_y) = run_make(args => ['COMPOSE=echo', 'reset'], stdin => "y\n");
	is($rc_reset_y, 0, 'make reset proceeds on "y" (stubbed)');
	like($out_reset_y, qr/^down -v$/m, 'make reset runs down -v when confirmed');
	like($out_reset_y, qr/^up -d$/m, 'make reset runs up -d when confirmed');

	my ($rc_db, $out_db) = run_make(args => ['-n', 'DB_NAME=alt_db', 'db']);
	is($rc_db, 0, 'make -n db exits 0');
	like($out_db, qr/mariadb -uroot.*alt_db/, 'db passes DB_NAME to mariadb');

	my ($rc_bk, $out_bk) = run_make(args => ['-n', 'ENV=prod', 'backup']);
	is($rc_bk, 0, 'make -n ENV=prod backup exits 0');
	like($out_bk, qr/docker-compose\.prod\.yml exec -T db .*mariadb-dump .*libuym_db/, 'backup dumps MariaDB via prod compose');
	like($out_bk, qr/tar -czf backups\/files-.*libuym_archive\/documents libuym_archive\/cfg/, 'backup archives documents and cfg');
}

done_testing();
