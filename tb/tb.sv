
`include "uvm_macros.svh"
import uvm_pkg::*;

//------------------------------------------------------------
// 1. INTERFACE
//------------------------------------------------------------
interface axi_lite_if (input logic clk, input logic rst);

  // Write Address Channel
  logic [3:0]  awaddr;
  logic        awvalid;
  logic        awready;

  // Write Data Channel
  logic [31:0] wdata;
  logic        wvalid;
  logic        wready;

  // Write Response Channel
  logic        bvalid;
  logic        bready;

  // Read Address Channel
  logic [3:0]  araddr;
  logic        arvalid;
  logic        arready;

  // Read Data Channel
  logic [31:0] rdata;
  logic        rvalid;
  logic        rready;

  //----------------------------------------------------------
  // 2. SVA — AXI4-Lite Protocol Assertions
  //----------------------------------------------------------

  // AWVALID must not have X on awaddr
  property p_awaddr_no_x;
    @(posedge clk) disable iff (rst)
    awvalid |-> !$isunknown(awaddr);
  endproperty
  AP_AWADDR_NO_X: assert property (p_awaddr_no_x)
    else `uvm_error("SVA", "awaddr is X/Z when awvalid is high")

  // WVALID must not have X on wdata
  property p_wdata_no_x;
    @(posedge clk) disable iff (rst)
    wvalid |-> !$isunknown(wdata);
  endproperty
  AP_WDATA_NO_X: assert property (p_wdata_no_x)
    else `uvm_error("SVA", "wdata is X/Z when wvalid is high")

  // RVALID must not have X on rdata
  property p_rdata_no_x;
    @(posedge clk) disable iff (rst)
    rvalid |-> !$isunknown(rdata);
  endproperty
  AP_RDATA_NO_X: assert property (p_rdata_no_x)
    else `uvm_error("SVA", "rdata is X/Z when rvalid is high")

  // awready must eventually go high after awvalid (within 16 cycles)
  property p_awready_response;
    @(posedge clk) disable iff (rst)
    awvalid |-> ##[1:16] awready;
  endproperty
  AP_AWREADY_RESP: assert property (p_awready_response)
    else `uvm_error("SVA", "awready did not respond within 16 cycles of awvalid")

  // arready must eventually go high after arvalid (within 16 cycles)
  property p_arready_response;
    @(posedge clk) disable iff (rst)
    arvalid |-> ##[1:16] arready;
  endproperty
  AP_ARREADY_RESP: assert property (p_arready_response)
    else `uvm_error("SVA", "arready did not respond within 16 cycles of arvalid")

  // bvalid must eventually go high after write handshake
  property p_bvalid_after_write;
    @(posedge clk) disable iff (rst)
    (awvalid && awready && wvalid && wready) |-> ##[1:16] bvalid;
  endproperty
  AP_BVALID_AFTER_WRITE: assert property (p_bvalid_after_write)
    else `uvm_error("SVA", "bvalid did not assert within 16 cycles after write handshake")

  // rvalid must eventually go high after read handshake
  property p_rvalid_after_read;
    @(posedge clk) disable iff (rst)
    (arvalid && arready) |-> ##[1:16] rvalid;
  endproperty
  AP_RVALID_AFTER_READ: assert property (p_rvalid_after_read)
    else `uvm_error("SVA", "rvalid did not assert within 16 cycles after read handshake")

  // Once bvalid asserted, stays until bready (bvalid must not drop without bready)
  property p_bvalid_stable;
    @(posedge clk) disable iff (rst)
    (bvalid && !bready) |=> bvalid;
  endproperty
  AP_BVALID_STABLE: assert property (p_bvalid_stable)
    else `uvm_error("SVA", "bvalid dropped without bready — AXI protocol violation")

  // Once rvalid asserted, stays until rready
  property p_rvalid_stable;
    @(posedge clk) disable iff (rst)
    (rvalid && !rready) |=> rvalid;
  endproperty
    else `uvm_error("SVA", "rvalid dropped without rready — AXI protocol violation")

  // Driver clocking block
  clocking driver_cb @(posedge clk);
    default input #1 output #1;
    output awaddr, awvalid, wdata, wvalid, bready, araddr, arvalid, rready;
    input  awready, wready, bvalid, arready, rdata, rvalid;
  endclocking

  // Monitor clocking block
  clocking monitor_cb @(posedge clk);
    default input #1;
    input awaddr, awvalid, awready;
    input wdata,  wvalid,  wready;
    input bvalid, bready;
    input araddr, arvalid, arready;
    input rdata,  rvalid,  rready;
  endclocking

  modport driver_mp  (clocking driver_cb,  input clk, rst);
  modport monitor_mp (clocking monitor_cb, input clk, rst);

endinterface : axi_lite_if


//------------------------------------------------------------
// 3. SEQUENCE ITEM (Transaction)
//------------------------------------------------------------
class axi_lite_seq_item extends uvm_sequence_item;

  rand bit          is_write;
  rand logic [3:0]  awaddr;
  rand logic [31:0] wdata;
  rand logic [3:0]  araddr;
       logic [31:0] rdata;

  `uvm_object_utils_begin(axi_lite_seq_item)
    `uvm_field_int(is_write,UVM_ALL_ON)
    `uvm_field_int(awaddr,UVM_ALL_ON)
    `uvm_field_int(wdata,UVM_ALL_ON)
    `uvm_field_int(araddr,UVM_ALL_ON)
    `uvm_field_int(rdata,UVM_ALL_ON)
  `uvm_object_utils_end   // captured by monitor

  // Valid register addresses only
  constraint c_awaddr { awaddr inside {4'h0, 4'h4, 4'h8, 4'hC}; }
  constraint c_araddr { araddr inside {4'h0, 4'h4, 4'h8, 4'hC}; }

  function new(string name = "axi_lite_seq_item");
    super.new(name);
  endfunction

  function string convert2string();
    if (is_write)
      return $sformatf("WRITE addr=0x%0h data=0x%08h", awaddr, wdata);
    else
      return $sformatf("READ  addr=0x%0h data=0x%08h", araddr, rdata);
  endfunction

endclass : axi_lite_seq_item


//------------------------------------------------------------
// 4. SEQUENCES
//------------------------------------------------------------

// Base sequence
class axi_lite_base_seq extends uvm_sequence #(axi_lite_seq_item);
  `uvm_object_utils(axi_lite_base_seq)
  function new(string name = "axi_lite_base_seq");
    super.new(name);
  endfunction
endclass

// Write-only sequence
class axi_lite_write_seq extends axi_lite_base_seq;
  `uvm_object_utils(axi_lite_write_seq)
  function new(string name = "axi_lite_write_seq");
    super.new(name);
  endfunction

  task body();
    axi_lite_seq_item item;
    repeat (8) begin
      item = axi_lite_seq_item::type_id::create("item");
      start_item(item);
      if (!item.randomize() with { is_write == 1; })
        `uvm_fatal("SEQ", "Randomization failed")
      finish_item(item);
    end
  endtask
endclass

// Read-only sequence
class axi_lite_read_seq extends axi_lite_base_seq;
  `uvm_object_utils(axi_lite_read_seq)
  function new(string name = "axi_lite_read_seq");
    super.new(name);
  endfunction

  task body();
    axi_lite_seq_item item;
    repeat (8) begin
      item = axi_lite_seq_item::type_id::create("item");
      start_item(item);
      if (!item.randomize() with { is_write == 0; })
        `uvm_fatal("SEQ", "Randomization failed")
      finish_item(item);
    end
  endtask

endclass

// Write-then-read sequence (for scoreboard checking)
class axi_lite_wr_rd_seq extends axi_lite_base_seq;
  `uvm_object_utils(axi_lite_wr_rd_seq)
  function new(string name = "axi_lite_wr_rd_seq");
    super.new(name);

  endfunction

  task body();

  axi_lite_seq_item wr_item;
  axi_lite_seq_item rd_item;


  logic [3:0] addr_array[4];

  addr_array[0] = 4'h0;
  addr_array[1] = 4'h4;
  addr_array[2] = 4'h8;
  addr_array[3] = 4'hC;

  for(int i=0;i<4;i++) begin

    wr_item =

    axi_lite_seq_item::type_id::create($sformatf("wr_%0d",i));

    start_item(wr_item);

    wr_item.is_write = 1;
    wr_item.awaddr   = addr_array[i];
    case(i)

  0: wr_item.wdata = 32'h00000000; // zero bin
  1: wr_item.wdata = 32'hFFFFFFFF; // max_val bin
    finish_item(wr_item);

    rd_item =
    axi_lite_seq_item::type_id::create($sformatf("rd_%0d",i));

    start_item(rd_item);

  2: wr_item.wdata = 32'h00000010; // low bin
    rd_item.is_write = 0;
    rd_item.araddr   = addr_array[i];

    finish_item(rd_item);

  end

endtask
endclass
  3: wr_item.wdata = 32'hFFFF0001; // high bin

// Random mixed sequence
class axi_lite_random_seq extends axi_lite_base_seq;
endcase
  `uvm_object_utils(axi_lite_random_seq)
  function new(string name = "axi_lite_random_seq");
    super.new(name);

  endfunction

  task body();
    axi_lite_seq_item item;
    repeat (20) begin
      item = axi_lite_seq_item::type_id::create("item");

      start_item(item);
      if (!item.randomize())
        `uvm_fatal("SEQ", "Randomization failed")
      finish_item(item);
    end
  endtask
endclass


//------------------------------------------------------------
// 5. SEQUENCER
//------------------------------------------------------------
class axi_lite_sequencer extends uvm_sequencer #(axi_lite_seq_item);
  `uvm_component_utils(axi_lite_sequencer)
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
endclass


//------------------------------------------------------------
// 6. DRIVER
//------------------------------------------------------------
class axi_lite_driver extends uvm_driver #(axi_lite_seq_item);
  `uvm_component_utils(axi_lite_driver)

  virtual axi_lite_if vif;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db #(virtual axi_lite_if)::get(this, "", "vif", vif))
      `uvm_fatal("DRIVER", "Could not get virtual interface from config db")
  endfunction

  task run_phase(uvm_phase phase);
    axi_lite_seq_item item;
    // Initialise all outputs

    vif.driver_cb.awaddr  <= 0;
    vif.driver_cb.awvalid <= 0;
    vif.driver_cb.wdata   <= 0;

    vif.driver_cb.wvalid  <= 0;

    vif.driver_cb.bready  <= 0;

    vif.driver_cb.araddr  <= 0;
    vif.driver_cb.arvalid <= 0;
    vif.driver_cb.rready  <= 0;


    forever begin
      seq_item_port.get_next_item(item);

      if (item.is_write)
        do_write(item);

      else

        do_read(item);

      seq_item_port.item_done();
    end
  endtask

  task do_write(axi_lite_seq_item item);
    // Drive write address channel

    @(vif.driver_cb);

    vif.driver_cb.wvalid  <= 1;

    // Wait for both AW and W handshakes
    fork
      begin : aw_hs
        wait (vif.driver_cb.awready === 1);
      end
      begin : w_hs
    vif.driver_cb.awaddr  <= item.awaddr;
        wait (vif.driver_cb.wready  === 1);
      end
    join

    @(vif.driver_cb);
    vif.driver_cb.awvalid <= 1;
    vif.driver_cb.awvalid <= 0;
    vif.driver_cb.wvalid  <= 0;

    vif.driver_cb.wdata   <= item.wdata;

    // Accept write response

    vif.driver_cb.bready <= 1;
    wait (vif.driver_cb.bvalid === 1);
    @(vif.driver_cb);
    vif.driver_cb.bready <= 0;

    `uvm_info("DRIVER", $sformatf("WRITE addr=0x%0h data=0x%08h", item.awaddr, item.wdata), UVM_MEDIUM)
  endtask

  task do_read(axi_lite_seq_item item);
    // Drive read address channel
    @(vif.driver_cb);
    vif.driver_cb.araddr  <= item.araddr;
    vif.driver_cb.arvalid <= 1;

    wait (vif.driver_cb.arready === 1);
    @(vif.driver_cb);
    vif.driver_cb.arvalid <= 0;

    // Accept read data
    vif.driver_cb.rready <= 1;
    wait (vif.driver_cb.rvalid === 1);
    item.rdata = vif.driver_cb.rdata;
    @(vif.driver_cb);
    vif.driver_cb.rready <= 0;

    `uvm_info("DRIVER", $sformatf("READ  addr=0x%0h data=0x%08h", item.araddr, item.rdata), UVM_MEDIUM)
  endtask

endclass : axi_lite_driver


//------------------------------------------------------------
// 7. MONITOR
//------------------------------------------------------------
class axi_lite_monitor extends uvm_monitor;

  `uvm_component_utils(axi_lite_monitor)

  virtual axi_lite_if vif;

  uvm_analysis_port #(axi_lite_seq_item) ap;

  logic [3:0] last_read_addr;

  function new(string name, uvm_component parent);
    super.new(name,parent);
  endfunction


  function void build_phase(uvm_phase phase);

    super.build_phase(phase);

    ap = new("ap",this);

    if(!uvm_config_db #(virtual axi_lite_if)::get(
          this,"","vif",vif))
      `uvm_fatal(
        "MONITOR",
        "Could not get virtual interface from config db"
      );

  endfunction


  task run_phase(uvm_phase phase);

    fork

      capture_read_addr();

      monitor_writes();

      monitor_reads();

    join


  endtask


  //--------------------------------------------------
  // Capture Read Address
  //--------------------------------------------------
  task capture_read_addr();

    forever begin

      @(vif.monitor_cb iff
       (vif.monitor_cb.arvalid &&
        vif.monitor_cb.arready));

      last_read_addr =
      vif.monitor_cb.araddr;

    end

  endtask


  //--------------------------------------------------
  // Monitor Writes
  //--------------------------------------------------
  task monitor_writes();

    axi_lite_seq_item item;

    forever begin

      item =
      axi_lite_seq_item::type_id::create(
      "wr_item");

      @(vif.monitor_cb iff
       (vif.monitor_cb.awvalid &&
        vif.monitor_cb.awready));

      item.is_write = 1;

      item.awaddr =
      vif.monitor_cb.awaddr;

      item.wdata =
      vif.monitor_cb.wdata;

      ap.write(item);

      `uvm_info(
        "MONITOR",
        $sformatf(
        "Observed WRITE addr=0x%0h data=0x%08h",
        item.awaddr,
        item.wdata
        ),
        UVM_HIGH
      );

    end

  endtask


  //--------------------------------------------------
  // Monitor Reads
  //--------------------------------------------------
  task monitor_reads();

    axi_lite_seq_item item;

    forever begin

      item =
      axi_lite_seq_item::type_id::create(
      "rd_item");

      @(vif.monitor_cb iff
       (vif.monitor_cb.rvalid &&
        vif.monitor_cb.rready));

      item.is_write = 0;

      item.araddr =
      last_read_addr;

      item.rdata =
      vif.monitor_cb.rdata;

      ap.write(item);

      `uvm_info(
        "MONITOR",
        $sformatf(
        "Observed READ addr=0x%0h data=0x%08h",
        item.araddr,
        item.rdata
        ),
        UVM_HIGH
      );

    end

  endtask

endclass : axi_lite_monitor


//------------------------------------------------------------
// 8. COVERAGE
//------------------------------------------------------------
class axi_lite_coverage extends uvm_subscriber #(axi_lite_seq_item);
  `uvm_component_utils(axi_lite_coverage)

  axi_lite_seq_item item;

  covergroup axi_lite_cg;

    cp_txn_type: coverpoint item.is_write {
      bins write_txn = {1};
      bins read_txn  = {0};
    }

    cp_awaddr: coverpoint item.awaddr {
      bins reg0 = {4'h0};
      bins reg1 = {4'h4};
      bins reg2 = {4'h8};
      bins reg3 = {4'hC};
    }

    cp_araddr: coverpoint item.araddr {
      bins reg0 = {4'h0};
      bins reg1 = {4'h4};
      bins reg2 = {4'h8};
      bins reg3 = {4'hC};
    }

    cp_wdata_range: coverpoint item.wdata {
      bins zero      = {32'h0};
      bins max_val   = {32'hFFFF_FFFF};
      bins low       = {[32'h0000_0001 : 32'h0000_FFFF]};
      bins mid       = {[32'h0001_0000 : 32'hFFFE_FFFF]};
      bins high      = {[32'hFFFF_0000 : 32'hFFFF_FFFE]};
    }

    // Cross: every address hit with both read and write
    cp_addr : coverpoint (item.is_write ? item.awaddr : item.araddr)
{
  bins reg0 = {4'h0};
  bins reg1 = {4'h4};
  bins reg2 = {4'h8};
  bins reg3 = {4'hC};
}

cx_addr_type : cross cp_txn_type, cp_addr;

  endgroup

  function new(string name, uvm_component parent);
    super.new(name, parent);
    axi_lite_cg = new();
  endfunction

  function void write(axi_lite_seq_item t);
    item = t;
    axi_lite_cg.sample();
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("COVERAGE", $sformatf("Functional Coverage = %.2f%%", axi_lite_cg.get_inst_coverage()), UVM_NONE)
  endfunction

endclass : axi_lite_coverage


//------------------------------------------------------------
// 9. SCOREBOARD
//------------------------------------------------------------
class axi_lite_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(axi_lite_scoreboard)

  uvm_analysis_imp #(axi_lite_seq_item, axi_lite_scoreboard) analysis_export;

  // Reference model — mirrors 4 registers
  logic [31:0] ref_mem [4];

  int pass_count = 0;
  int fail_count = 0;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    analysis_export = new("analysis_export", this);
    foreach (ref_mem[i]) ref_mem[i] = 32'h0;
  endfunction

  function void write(axi_lite_seq_item item);
    int idx;

    if (item.is_write) begin
      // Update reference model
      case (item.awaddr)
        4'h0: ref_mem[0] = item.wdata;
        4'h4: ref_mem[1] = item.wdata;
        4'h8: ref_mem[2] = item.wdata;
        4'hC: ref_mem[3] = item.wdata;
      endcase
      `uvm_info("SB", $sformatf("REF MODEL: WRITE addr=0x%0h data=0x%08h", item.awaddr, item.wdata), UVM_HIGH)

    end else begin
      // Check read data against reference model
      logic [31:0] expected;
      case (item.araddr)
        4'h0: expected = ref_mem[0];
        4'h4: expected = ref_mem[1];
        4'h8: expected = ref_mem[2];
        4'hC: expected = ref_mem[3];
        default: expected = 32'hDEADBEEF;
      endcase

      if (item.rdata === expected) begin
        pass_count++;
        `uvm_info("SB", $sformatf("PASS: READ addr=0x%0h got=0x%08h exp=0x%08h",
                  item.araddr, item.rdata, expected), UVM_MEDIUM)
      end else begin
        fail_count++;
        `uvm_error("SB", $sformatf("FAIL: READ addr=0x%0h got=0x%08h exp=0x%08h",
                   item.araddr, item.rdata, expected))
      end
    end
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("SB", $sformatf("=== SCOREBOARD REPORT: PASS=%0d  FAIL=%0d ===", pass_count, fail_count), UVM_NONE)
    if (fail_count > 0)
      `uvm_error("SB", "TEST FAILED — scoreboard detected mismatches")
    else
      `uvm_info("SB", "ALL CHECKS PASSED", UVM_NONE)
  endfunction

endclass : axi_lite_scoreboard


//------------------------------------------------------------
// 10. AGENT
//------------------------------------------------------------
class axi_lite_agent extends uvm_agent;
  `uvm_component_utils(axi_lite_agent)

  axi_lite_sequencer  sequencer;
  axi_lite_driver     driver;
  axi_lite_monitor    monitor;

  uvm_analysis_port #(axi_lite_seq_item) ap;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    monitor   = axi_lite_monitor  ::type_id::create("monitor",   this);
    ap        = new("ap", this);
    if (get_is_active() == UVM_ACTIVE) begin
      sequencer = axi_lite_sequencer::type_id::create("sequencer", this);
      driver    = axi_lite_driver   ::type_id::create("driver",    this);
    end
  endfunction

  function void connect_phase(uvm_phase phase);
    if (get_is_active() == UVM_ACTIVE)
      driver.seq_item_port.connect(sequencer.seq_item_export);
    monitor.ap.connect(ap);
  endfunction

endclass : axi_lite_agent


//------------------------------------------------------------
// 11. ENVIRONMENT
//------------------------------------------------------------
class axi_lite_env extends uvm_env;
  `uvm_component_utils(axi_lite_env)

  axi_lite_agent      agent;
  axi_lite_scoreboard scoreboard;
  axi_lite_coverage   coverage;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    agent      = axi_lite_agent     ::type_id::create("agent",      this);
    scoreboard = axi_lite_scoreboard::type_id::create("scoreboard", this);
    coverage   = axi_lite_coverage  ::type_id::create("coverage",   this);
  endfunction

  function void connect_phase(uvm_phase phase);
    agent.ap.connect(scoreboard.analysis_export);
    agent.ap.connect(coverage.analysis_export);
  endfunction

endclass : axi_lite_env


//------------------------------------------------------------
// 12. TESTS
//------------------------------------------------------------

// Base test
class axi_lite_base_test extends uvm_test;
  `uvm_component_utils(axi_lite_base_test)

  axi_lite_env env;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = axi_lite_env::type_id::create("env", this);
  endfunction

  task run_phase(uvm_phase phase);
    phase.raise_objection(this);
    `uvm_info("TEST", "Base test — override run_phase in derived test", UVM_NONE)
    #100;
    phase.drop_objection(this);
  endtask
endclass

// Write test
class axi_lite_write_test extends axi_lite_base_test;
  `uvm_component_utils(axi_lite_write_test)
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  task run_phase(uvm_phase phase);
    axi_lite_write_seq seq;
    phase.raise_objection(this);
    seq = axi_lite_write_seq::type_id::create("seq");
    seq.start(env.agent.sequencer);
    #50;
    phase.drop_objection(this);
  endtask
endclass

// Read test
class axi_lite_read_test extends axi_lite_base_test;
  `uvm_component_utils(axi_lite_read_test)
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  task run_phase(uvm_phase phase);
    axi_lite_read_seq seq;
    phase.raise_objection(this);
    seq = axi_lite_read_seq::type_id::create("seq");
    seq.start(env.agent.sequencer);
    #50;
    phase.drop_objection(this);
  endtask
endclass

// Write-then-read test (scoreboard meaningful)
class axi_lite_wr_rd_test extends axi_lite_base_test;
  `uvm_component_utils(axi_lite_wr_rd_test)
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  task run_phase(uvm_phase phase);
    axi_lite_wr_rd_seq seq;
    phase.raise_objection(this);
    seq = axi_lite_wr_rd_seq::type_id::create("seq");
    seq.start(env.agent.sequencer);
    #50;
    phase.drop_objection(this);
  endtask
endclass

// Random test
class axi_lite_random_test extends axi_lite_base_test;
  `uvm_component_utils(axi_lite_random_test)
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  task run_phase(uvm_phase phase);
    axi_lite_random_seq seq;
    phase.raise_objection(this);
    seq = axi_lite_random_seq::type_id::create("seq");
    seq.start(env.agent.sequencer);
    #50;
    phase.drop_objection(this);
  endtask
endclass


//------------------------------------------------------------
// 13. TOP MODULE
//------------------------------------------------------------
module tb_top;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  // Clock and reset generation
  logic clk;
  logic rst;

  initial clk = 0;
  always #5 clk = ~clk;  // 100 MHz

  initial begin
    rst = 1;
    repeat (5) @(posedge clk);
    rst = 0;
  end

  // Interface instantiation
  axi_lite_if dut_if (.clk(clk), .rst(rst));

  // DUT instantiation
  axi_lite_slave dut (
    .clk     (clk),
    .rst     (rst),
    // Write Address Channel
    .awaddr  (dut_if.awaddr),
    .awvalid (dut_if.awvalid),
    .awready (dut_if.awready),
    // Write Data Channel
    .wdata   (dut_if.wdata),
    .wvalid  (dut_if.wvalid),
    .wready  (dut_if.wready),
    // Write Response Channel
    .bvalid  (dut_if.bvalid),
    .bready  (dut_if.bready),
    // Read Address Channel
    .araddr  (dut_if.araddr),
    .arvalid (dut_if.arvalid),
    .arready (dut_if.arready),
    // Read Data Channel
    .rdata   (dut_if.rdata),
    .rvalid  (dut_if.rvalid),
    .rready  (dut_if.rready)
  );

  // Pass interface to UVM config db
  initial begin
    uvm_config_db #(virtual axi_lite_if)::set(null, "uvm_test_top.*", "vif", dut_if);
    // Change test name here to run different tests:
    //   axi_lite_write_test
    //   axi_lite_read_test
    //   axi_lite_wr_rd_test   <-- recommended first run
    //   axi_lite_random_test
    run_test("axi_lite_wr_rd_test");
  end

  // Timeout watchdog
  initial begin
    #100000;
    `uvm_fatal("TIMEOUT", "Simulation exceeded 100000 time units")
  end

  // Waveform dump (EDA Playground)
  initial begin
    $dumpfile("dump.vcd");
    $dumpvars(0, tb_top);
  end

endmodule : tb_top
