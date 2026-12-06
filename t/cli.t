use strict;
use warnings;
use Test::More;
use File::Temp qw(tempfile);
use IPC::Open3 qw(open3);
use Symbol qw(gensym);
use JSON::PP qw(decode_json encode_json);
sub call {
 my $err=gensym; my $pid=open3(my $in,my $out,$err,$^X,'rubric.pl',@_);
 close $in;
 my ($txt,$notes); { local $/; $txt=<$out>//''; $notes=<$err>//'' }
 waitpid $pid,0; return ($?>>8,$txt,$notes);
}
my ($rc,$txt,$err)=call('examples/calibration.json');
is $rc,0,'non-gate reports findings but succeeds';
is $err,'','stderr clean';
my $r=decode_json($txt);
my ($clarity,$ev)=@{$r->{criteria}};
is $ev->{rounds}[0]{mean_signed_delta},0,'opposing differences cancel';
is $ev->{rounds}[0]{mean_absolute_delta},2,'absolute difference remains';
is_deeply $ev->{drift},{from=>'baseline',to=>'followup',change=>2},'drift skips empty round';
is $clarity->{pairs},3,'missing score excluded from completed pairs';
is $ev->{adjudication_count},4,'threshold is inclusive';
is_deeply [grep {$_->{kind} eq 'missing'} @{$r->{issues}}],
 [{kind=>'missing',work=>'sample-04',round=>'followup',criterion=>'clarity',markers=>['review-b']}],
 'missing marker named';
is((call('--gate','examples/calibration.json'))[0],1,'gate fails with findings');

open my $f,'<:raw','examples/calibration.json' or die $!;
my $source=decode_json(do {local $/; <$f>});
sub invoke_input {
 my ($input,@args)=@_; my ($fp,$path)=tempfile(UNLINK=>1);
 print {$fp} encode_json($input);close $fp;return call(@args,$path);
}
my %reverse=%$source; $reverse{scores}=[reverse @{$source->{scores}}];$reverse{work}=[reverse @{$source->{work}}];
is((invoke_input(\%reverse))[1],$txt,'report stable across input record ordering');

my %dup=%$source; $dup{scores}=[@{$source->{scores}},$source->{scores}[0]];
my ($duprc,undef,$duperr)=invoke_input(\%dup);
is $duprc,2,'duplicate is input error'; like $duperr,qr/duplicate score/,'duplicate diagnostic';

my %bad=%$source; $bad{scores}=[{ %{$source->{scores}[0]},score=>6 }];
is((invoke_input(\%bad))[0],2,'score outside rubric is input error');

my %zero=%$source; $zero{scores}=[ {work=>'sample-01',criterion=>'evidence',marker=>'review-a',score=>0},{work=>'sample-01',criterion=>'evidence',marker=>'review-b',score=>0} ];
my $z=decode_json((invoke_input(\%zero))[1]);
is $z->{criteria}[1]{pairs},1,'zero scores count as present';
is $z->{criteria}[0]{mean_signed_delta},undef,'no pairs means null, not zero';
my %clean=%$source; $clean{work}=[$source->{work}[0]]; $clean{scores}=[map {{%$_,score=>2}} grep {$_->{work} eq 'sample-01'} @{$source->{scores}}];
is((invoke_input(\%clean,'--gate'))[0],0,'clean data passes gate');
done_testing();
