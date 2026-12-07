#!/usr/bin/perl
# Hitung statistik repositori -> tulis yatsi_stats.json ke folder html tiap bahasa.
# Pakai: perl yatsi_stats.pl libuym_archive   (jalankan sebagai user eprints)
use strict; use warnings;
use lib '/opt/eprints3/perl_lib';
use EPrints;

my $id   = shift @ARGV or die "Pakai: perl $0 <archive_id>\n";
my $ep   = EPrints->new;
my $repo = $ep->repository($id) or die "Archive '$id' tidak ditemukan\n";

my $ds = $repo->dataset('archive');          # hanya dokumen yang sudah publish
my $total = $ds->count($repo);

sub by_type {
    my ($t) = @_;
    my $s = $ds->prepare_search(filters => [{ meta_fields => ['type'], value => $t, match => 'EX' }]);
    return $s->perform_search->count;
}
my $thesis  = by_type('thesis');
my $article = by_type('article');
my $users   = $repo->dataset('user')->count($repo);

my $json = sprintf('{"total":%d,"thesis":%d,"article":%d,"users":%d}', $total, $thesis, $article, $users);
for my $lang (@{ $repo->config('languages') }) {
    my $file = $repo->config('htdocs_path') . "/$lang/yatsi_stats.json";
    open(my $fh, '>', $file) or do { warn "Gagal tulis $file: $!\n"; next };
    print $fh $json; close $fh;
    print "OK $file => $json\n";
}
$repo->terminate;