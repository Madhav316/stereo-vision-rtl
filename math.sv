module math(input [7:0] x,y,input [16:0] a,b,output ok);
 wire [7:0] d;
 wire [16:0] z;
 abs8 sub(x,y,d);
 choose u(a,b,z);
 wire signed [8:0] diff=$signed({1'b0,x})-$signed({1'b0,y});
 wire prior=(a[16:4]<b[16:4])||((a[16:4]==b[16:4])&&(a[3:0]<=b[3:0]));
 assign ok=({1'b0,d}==(diff[8]?-diff:diff)) && (z==(prior?a:b));
endmodule
