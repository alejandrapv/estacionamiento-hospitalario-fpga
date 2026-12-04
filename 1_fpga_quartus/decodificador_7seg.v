
module decodificador_7seg (
    input  wire [4:0] simbolo,
    output wire [7:0] hex
);

    reg [6:0] seg;   

    always @(*) begin
        case (simbolo)
            5'd0:  seg = 7'h3F;
            5'd1:  seg = 7'h06;
            5'd2:  seg = 7'h5B;
            5'd3:  seg = 7'h4F;
            5'd4:  seg = 7'h66;
            5'd5:  seg = 7'h6D;
            5'd6:  seg = 7'h7D;
            5'd7:  seg = 7'h07;
            5'd8:  seg = 7'h7F;
            5'd9:  seg = 7'h6F;
            5'd10: seg = 7'h77;  
            5'd11: seg = 7'h7C;   
            5'd12: seg = 7'h39;   
            5'd13: seg = 7'h5E;   
            5'd14: seg = 7'h79; 
            5'd15: seg = 7'h71;   
            5'd17: seg = 7'h50;   
            5'd18: seg = 7'h3E;   
            5'd19: seg = 7'h5C;   
            5'd20: seg = 7'h40;   
            default: seg = 7'h00; 
        endcase
    end

    assign hex = {1'b1, ~seg};  
endmodule
