#!/usr/bin/env perl
use strict;
use warnings;
use JSON::PP qw(decode_json);
use Getopt::Long qw(GetOptions);
my ($gate,$help);
GetOptions('gate'=>\$gate,'help'=>\$help) or exit 2;
if ($help) { print "Usage: perl rubric.pl [--gate] INPUT.json\n"; exit 0 }
sub fail { print STDERR "rubric: $_[0]\n"; exit 2 }
@ARGV==1 or fail('expected one input file');
open my $in,'<:raw',$ARGV[0] or fail("could not open input: $!");
my $bytes=do {local $/; <$in>};
my $data=eval { decode_json($bytes // '') };
ref($data) eq 'HASH' or fail('expected a JSON object');
sub list { ref($_[0]) eq 'ARRAY' or fail("$_[1] must be an array"); return @{$_[0]} }
sub id { defined $_[0] && !ref $_[0] && $_[0]=~ /\A[A-Za-z0-9_-]{1,64}\z/ or fail("invalid $_[1] identifier"); return $_[0] }
sub bounded {
 my ($n,$max,$what)=@_;
 defined $n && !ref($n) && "$n" =~ /\A(?:0|[1-9][0-9]{0,5})\z/ && $n <= $max or fail("invalid $what");
 return 0+$n;
}
my @markers=list($data->{markers},'markers');
@markers==2 or fail('exactly two ordered markers required');
@markers=map { id($_,'marker') } @markers;
$markers[0] ne $markers[1] or fail('markers must differ');
my %valid=map {$_=>1} @markers;
my @rounds=map {id($_,'round')} list($data->{rounds},'rounds');
@rounds or fail('at least one round required');
my %round; for (@rounds) { !$round{$_}++ or fail("duplicate round $_") }
ref($data->{criteria}) eq 'HASH' && keys %{$data->{criteria}} or fail('criteria must be a nonempty object');
my %criteria;
for my $k (sort keys %{$data->{criteria}}) {
 id($k,'criterion'); my $c=$data->{criteria}{$k};
 ref($c) eq 'HASH' or fail("invalid criterion $k");
 my $m=bounded($c->{max},10000,"max for $k"); $m>0 or fail("max for $k must be positive");
 my $t=bounded($c->{threshold},$m,"threshold for $k"); $t>0 or fail("threshold for $k must be positive");
 $criteria{$k}=[$m,$t];
}
my (%work,%scores,%stat,%by,@issues);
for my $row (list($data->{work},'work')) {
 ref($row) eq 'HASH' or fail('work record must be an object');
 my $id=id($row->{id},'work'); my $r=id($row->{round},'round');
 exists $round{$r} or fail("unknown round $r");
 !exists $work{$id} or fail("duplicate work $id");
 $work{$id}=$r;
}
keys %work or fail('at least one work record required');
for my $row (list($data->{scores},'scores')) {
 ref($row) eq 'HASH' or fail('score record must be an object');
 my ($id,$m,$c)=map {id($row->{$_},$_)} qw(work marker criterion);
 exists $work{$id} or fail("unknown work $id");
 exists $valid{$m} or fail("unknown marker $m");
 exists $criteria{$c} or fail("unknown criterion $c");
 !exists $scores{$id}{$c}{$m} or fail("duplicate score $id/$c/$m");
 $scores{$id}{$c}{$m}=bounded($row->{score},$criteria{$c}[0],"score for $id/$c/$m");
}
for my $id (sort keys %work) {
 my $r=$work{$id};
 for my $c (sort keys %criteria) {
   my $grades=$scores{$id}{$c} // {};
   my @missing=grep {!exists $grades->{$_}} @markers;
   if (@missing) {push @issues,{kind=>'missing',work=>$id,round=>$r,criterion=>$c,markers=>\@missing};next}
   my ($a,$b)=@{$grades}{@markers}; my $d=$b-$a;
   for my $s ($stat{$c}//=[0,0,0,0],$by{$c}{$r}//=[0,0,0,0]) {
     $s->[0]++; $s->[1]+=$d; $s->[2]+=abs($d); $s->[3]++ if abs($d)>=$criteria{$c}[1];
   }
   if (abs($d)>=$criteria{$c}[1]) {push @issues,{kind=>'adjudicate',work=>$id,round=>$r,criterion=>$c,scores=>[$a,$b],delta=>$d}}
 }
}
sub mean { $_[1] ? 0+sprintf('%.4f',$_[0]/$_[1]) : undef }
sub metrics {my ($n,$sum,$abs,$flags)=@{$_[0] // [0,0,0,0]}; return {pairs=>$n,mean_signed_delta=>mean($sum,$n),mean_absolute_delta=>mean($abs,$n),adjudication_count=>$flags}}
my @out;
for my $c (sort keys %criteria) {
 my @series=map {{round=>$_,%{metrics($by{$c}{$_})}}} @rounds;
 my @seen=grep {$_->{pairs}} @series;
 my $drift;
 if (@seen>1) {
  my ($first,$last)=@seen[0,-1];
  my ($n1,$s1)=@{$by{$c}{$first->{round}}}; my ($n2,$s2)=@{$by{$c}{$last->{round}}};
  $drift={from=>$first->{round},to=>$last->{round},change=>mean($s2*$n1-$s1*$n2,$n1*$n2)};
 }
 push @out,{criterion=>$c,%{metrics($stat{$c})},rounds=>\@series,drift=>$drift};
}
binmode STDOUT,':raw';
print JSON::PP->new->canonical->pretty->utf8->encode({marker_order=>\@markers,criteria=>\@out,issues=>\@issues});
exit($gate && @issues ? 1 : 0);
