#!/usr/bin/env perl
# Read a LuaRocks manifest (e.g. https://luarocks.org/manifest-5.5) on stdin
# and print the latest installable version-revision for a package within a
# pinned major.minor series.
#
# Environment:
#   TITAN_SERIES  Required series prefix (e.g. "0.6").
#   ROCK_NAME     Optional rock name (default "titan").
use strict;
use warnings;

my $series = $ENV{TITAN_SERIES};
defined($series) && $series =~ /^[0-9]+(?:\.[0-9]+)*$/
  or die "resolve-titan-rock.pl: TITAN_SERIES must be a numeric series like 0.6\n";
my $rock = defined($ENV{ROCK_NAME}) && length($ENV{ROCK_NAME}) ? $ENV{ROCK_NAME} : 'titan';

local $/ = undef;
my $src = <STDIN>;
defined($src) && length($src)
  or die "resolve-titan-rock.pl: empty LuaRocks manifest on stdin\n";

my $depth = 0;
my ($in_repo, $in_rock, $seen_rock) = (0, 0, 0);
my ($cur_ver, $prev_key, $saw_eq) = (undef, undef, 0);
my %installable;

while ($src =~ /\G(?:
    \s+
  | --\[(=*)\[.*?\]\1\]
  | --[^\n]*
  | \[(=*)\[.*?\]\2\]
  | \[\s*(?:"((?:\\.|[^"\\])*)"|'((?:\\.|[^'\\])*)')\s*\]
  | (?:"((?:\\.|[^"\\])*)"|'((?:\\.|[^'\\])*)')
  | ([A-Za-z_][A-Za-z0-9_]*)
  | ([{}=])
  | (.)
)/gcsx) {
  if (defined $8) {
    my $tok = $8;
    if ($tok eq '=') {
      $saw_eq = 1;
    } elsif ($tok eq '{') {
      if ($depth == 0 && $saw_eq && defined($prev_key) && $prev_key eq 'repository') {
        $in_repo = 1;
      } elsif ($in_repo && $depth == 1 && $saw_eq && defined($prev_key)) {
        $in_rock = ($prev_key eq $rock);
        $seen_rock = 1 if $in_rock;
      } elsif ($in_rock && $depth == 2 && $saw_eq && defined($prev_key)) {
        $cur_ver = $prev_key;
      }
      $depth++;
      $prev_key = undef;
      $saw_eq = 0;
    } else { # '}'
      $depth--;
      die "resolve-titan-rock.pl: unbalanced '}' in manifest\n" if $depth < 0;
      $cur_ver = undef if $depth < 3;
      if ($in_rock && $depth < 2) {
        $in_rock = 0;
      }
      if ($in_repo && $depth == 0) {
        $in_repo = 0;
        last;
      }
      $prev_key = undef;
      $saw_eq = 0;
    }
  } elsif (defined $3 || defined $4 || defined $7) {
    $prev_key = defined($3) ? $3 : defined($4) ? $4 : $7;
    $saw_eq = 0;
  } elsif (defined $5 || defined $6) {
    my $str = defined($5) ? $5 : $6;
    if ($in_rock && defined($cur_ver) && $depth == 4
        && $saw_eq && defined($prev_key) && $prev_key eq 'arch') {
      $installable{$cur_ver} = 1 if $str eq 'src' || $str eq 'rockspec';
    }
    $prev_key = undef;
    $saw_eq = 0;
  } elsif (defined $9) {
    $prev_key = undef;
    $saw_eq = 0;
  }
}

die "resolve-titan-rock.pl: truncated manifest (unclosed tables)\n"
  if $depth != 0;
die "resolve-titan-rock.pl: package '$rock' not found in manifest repository\n"
  unless $seen_rock;

my @candidates = grep { /^\Q$series\E(?:\.[0-9]+)*-[0-9]+$/ } keys %installable;
die "resolve-titan-rock.pl: no installable $rock $series.x rock found in manifest\n"
  unless @candidates;

sub cmp_rock_version {
  my ($a_ver, $b_ver) = @_;
  my ($av, $ar) = split /-/, $a_ver, 2;
  my ($bv, $br) = split /-/, $b_ver, 2;
  my @ap = split /\./, $av;
  my @bp = split /\./, $bv;
  my $max = @ap > @bp ? scalar(@ap) : scalar(@bp);
  for (my $i = 0; $i < $max; $i++) {
    my $d = ($ap[$i] // 0) <=> ($bp[$i] // 0);
    return $d if $d != 0;
  }
  my $r = $ar <=> $br;
  return $r != 0 ? $r : ($a_ver cmp $b_ver);
}

my @sorted = sort { cmp_rock_version($a, $b) } @candidates;
print "$sorted[-1]\n";
