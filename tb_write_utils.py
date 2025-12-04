import re
import os
from collections import defaultdict
from hclib.server_data import server_data
from hclib.bw_utils import BwUtils
from hclib.constants import hcrc
from hclib import utils
from datetime import timedelta

class TbUtils(BwUtils):

    def __init__(self, tc_obj):
        super().__init__(tc_obj)
        self.cmd_fail_rc = hcrc.TEST_GEN_TB_TOOL_EXECUTION_FAIL
        self.event = self.tc_obj.event
        #a2a uses HIP_VISIBLE_DEVICES, this will contain the HIP numbers in order used by the command and then
        #to re-align the output
        self.a2a_gpus_hip_number = list()

    def _execute_tb_command(self, command: str, log_dir):
         """
         This method executes tb command
         Return command output and exit code
         """
         logfilepath = utils.create_test_log_file(logdir=log_dir)
         result, rc = self.out.run(command, event=self.tc_obj.event, logfilepath=logfilepath)
         return result, rc

    def __find_iter_time(self, runtime, transfers_count, iterations):
        """
        Calculate the runtime for each test by dividing total runtime with transfers_count
        """

        test_duration = round(runtime / (transfers_count*len(self.args['type'])))
        if not test_duration:
            # If the calculated test_duration is zero, return the positive iterations
            self.out.info(f'Individual transfer test runtime is zero. Performing the default iteration-based test.')
            return iterations
        self.out.info(f'Individual transfer test runs for {timedelta(seconds=test_duration)}')
        # NUM_ITERATIONS value should be specified with '-' to be considered as duration
        if isinstance(iterations, list):
            # set the same runtime for all saturation sizes
            iterations = [f'-{test_duration}']*len(iterations)
            return iterations
        return f'-{test_duration}'
    def get_pcie_bw_rates(self, result, bw_data_dict):
        """
        Get bandwidth rates between devices using transferbench
        Args:
            result: transferbench output to be analyzed
            bw_data_dict: empty dictionary
        Returns:
            src_str: amd-smi to hip converted source key string
            dst_str: amd-smi to hip converted destination key string
        """
        # The below are the result from transferbench that will be analysed to get the source key and destination key details
        # Transfer 00  |   50.936 GB/s |   21.080 ms |   1073741824 bytes | N -> G002:008 -> C0
        # Transfer 01  |   50.843 GB/s |   21.119 ms |   1073741824 bytes | C0 -> G002:008 -> N

        # result[-1] = N -> G002:008 -> C0 and strips the last element to get the source key.
        src_dst = result[-1].split('->')

        # exe is the source key = G002:008 (of this format)
        exe = src_dst[1].strip()

        # This condition if for pcie_bidi_peak in mi350 and mi355 product line
        # Transfer 00  |   49.353 GB/s |   21.756 ms |   1073741824 bytes | N -> G006.0:008 -> C1
        # N -> G006.0:008 -> C1 this needs to be analyzed to get the source and destination keys
        if self.args['directionality'] == "bidi" and self.args['bus_type'] == "pcie" and (server_data.product == "mi350x" or server_data.product == "mi355x"):
            # executor could be in 2 patterns based on TB version: 'GPU00.00:008' or 'G000.00:008'
            exe = re.search(r'(?:G|GPU)0*(\d+).(\d+):\d+', exe)
        else:
            # executor could be in 2 patterns based on TB version: 'GPU00:008' or 'G000:008'
            exe = re.search(r'(?:G|GPU)0*(\d+):\d+', exe)
        
        exe_str = 'G' + exe.group(1)
        src_str = src_dst[0].strip()

        # N -> G002:008 -> C0 or C0 -> G002:008 -> N are the two examples to determine the source key and destination key 
        # If src_str which is 0th element of "N -> G002:008 -> C0" then the source key will be the exe_str which is G002:008 = GPU02 in this example
        if src_str == 'N':
            # If src is N, then executor is the src
            src_str = exe_str

        # If dst_str which is last element of "C0 -> G002:008 -> N" then the destionation key will be the exe_str which is G002:008 = GPU02 in this example
        dst_str = src_dst[-1].strip()
        if dst_str == 'N':
            # If dst is N, then executor is the dst
            dst_str = exe_str
                    
        return src_str, dst_str

    def get_dma_bw_rates(self, result, bw_data_dict):
        """
        Get bandwidth rates between devices using transferbench
        Args:
            result: transferbench output to be analyzed
            bw_data_dict: empty dictionary
        Returns:
            src_str: amd-smi to hip converted source key string
            dst_str: amd-smi to hip converted destination key string
        """

        # Processes the last part of the result from transfer line to extract src and dst nodes.
        # Transfer line example is as follows:
        # Transfer 00  |   48.465 GB/s |   22.155 ms |   1073741824 bytes | C1 -> D006:001 -> G6
        # result[-1] = C1 -> D006:001 -> G6
        src_dst_line = result[-1]

        # src_dst = C1 -> D006:001 -> G6
        src_dst = src_dst_line.split('->')
        # src_str = C1 , strips the first part of the string to get the source key
        src_str = src_dst[0].strip()
        # dst_str = G6, strips the last part of the string to get the destination key
        dst_str = src_dst[-1].strip()

        return src_str, dst_str

    def get_hbm_bw_rates(self, result, mode, bw_data_dict):

        """
        Get bandwidth rates between devices using transferbench
        Args:
            result: transferbench output to be analyzed
            mode: defines the type of the test peak,p2p,read,write,add,copy,a2a
            bw_data_dict: empty dictionary
        Returns:
            src_str: amd-smi to hip converted source key string
            dst_str: amd-smi to hip converted destination key string
        """
        # There are different types of modes in hbm_bw test for MI308xhf and this function processes and returns the source and destination keys.
        if mode == 'read':
            # Transfer line example : Transfer 00  | 4325.767 GB/s |    0.248 ms |   1073741824 bytes | G4 -> G004:064 -> N
            # result[-1] = G4 -> G004:064 -> N we are storing this in src_dst_line
            src_dst_line = result[-1]
            # G4 -> G004:064 -> N , split the string to extract the source and dest keys.
            src_dst = src_dst_line.split('->')
            # src_dst[0] is the source and destination key which is G4 -> G004:064 -> N for this example is G4. 
            src_str = src_dst[0].strip()
            dst_str = src_dst[0].strip()
            
        if mode == 'write':
            # Transfer 00  | 2840.151 GB/s |    0.378 ms |   1073741824 bytes | N -> G005:064 -> G5
            # result[-1] = N -> G005:064 -> G5 we are storing this in src_dst_line
            src_dst_line = result[-1]
            # N -> G005:064 -> G5 , split the string to extract the source and dest keys.
            src_dst = src_dst_line.split('->')
            # src_dst[-1] is the source and destination key which is N -> G005:064 -> G5 for this example is G5.
            src_str = src_dst[-1].strip()
            dst_str = src_dst[-1].strip()

        if mode == 'copy':
            # Transfer 00  | 1435.380 GB/s |    0.748 ms |   1073741824 bytes | G5 -> G005:064 -> G5
            # result[-1] = G5 -> G005:064 -> G5 we are storing this in src_dst_line
            src_dst_line = result[-1]
            # G5 -> G005:064 -> G5, split the string to extract the source and dest keys.
            src_dst = src_dst_line.split('->')
            # src_dst[0] is the source and destination key which is G5 -> G005:064 -> G5 for this example is G5.
            src_str = src_dst[0].strip()
            dst_str = src_dst[0].strip()

        if mode == 'add':
            # Transfer 00  | 1063.624 GB/s |    1.010 ms |   1073741824 bytes | G5G5 -> G005:064 -> G5
            # result[-1] = G5G5 -> G005:064 -> G5 we are storing this in src_dst_line
            src_dst_line = result[-1]
            # G5G5 -> G005:064 -> G5 , split the string to extract the source and dest keys.
            src_dst = src_dst_line.split('->')
            # src_dst[-1] is the source and destination key which is G5G5 -> G005:064 -> G5 for this example is G5.
            src_str = src_dst[-1].strip()
            dst_str = src_dst[-1].strip()

        return src_str, dst_str

    def get_peak_bw_rates(self, result, mode):
        """
        Get bandwidth rates between devices using transferbench
        Args:
            result: transferbench output to be analyzed
            mode: defines the type of the test peak,p2p,read,write,add,copy,a2a
            bw_data_dict: empty dictionary
            
        Returns:
            bw_data_dict: bandwidth values in a dictionary
        """
        rc = hcrc.AGFHC_SUCCESS
        # Create a dictionary to store the B/W values
        bw_data_dict = {}
        actual_bw = 0 
        test_line_found = False
        # Analyse transferbench result
        for line in result.split('\n'):
            # Search for test_line = Test n: in result 
            test_line = re.search(r'Test \d+:', line)
            if test_line:
                test_line_found = True
                continue
            if test_line_found and r'Transfer ' in line:
                # Line containing following to process: Transfer 00  |   55.928 GB/s |   19.199 ms |   1073741824 bytes | C1 -> D005:001 -> G5
                line_split = line.split('|')       
                # Enters condition based on type of transfer and test
                if self.args['bus_type'] == 'dma':
                    src_str, dst_str = self.get_dma_bw_rates(line_split, bw_data_dict) 
                elif self.args['bus_type'] == 'hbm':
                    src_str, dst_str = self.get_hbm_bw_rates(line_split, mode, bw_data_dict)                   
                else:
                    src_str, dst_str = self.get_pcie_bw_rates(line_split, bw_data_dict)
                
                # Converts the amd-smi gpu node to hip node
                src_str = self.node_str_to_hip_str(src_str)
                dst_str = self.node_str_to_hip_str(dst_str)

                # Extract the bandwidth value from line
                bw_line = line_split[1]
                bw = bw_line.strip()

                # For bidirectional, 2 transfer rates will be recorded
                # Example of the transfer rate calculation for a bidi test
                # Transfer 00  |   50.939 GB/s |   21.079 ms |   1073741824 bytes | N -> G003:008 -> C0
                # Transfer 01  |   50.870 GB/s |   21.108 ms |   1073741824 bytes | C0 -> G003:008 -> N
                # With respect to the above example actual_bw = Transfer 00 (GB/s)+ Transfer 01 (GB/s) 
                # This is applicable for all the bidi test as we will have two transfer rates recorded
                if actual_bw:
                    actual_bw += float(bw.split()[0])
                else:
                    actual_bw = float(bw.split()[0])

            # If "aggregate" is found in the result line, then it is the end of transfer rate info, reset the variables here      
            if 'Aggregate' in line:
                test_line_found = False
                bw_line_one = True
                # Construct the bw_data in a dictionary with keys based on src and dst
                if src_str not in bw_data_dict:
                    # To avoid key error this condition is included
                    bw_data_dict[src_str] = {}
                bw_data_dict[src_str][dst_str] = round(actual_bw, 2)
                actual_bw = 0
        
        # This condition is to check if bw_data_dict is populated with the right keys. 
        # If its empty that means the result from transferbench did not get parsed properly
        if len(bw_data_dict) == 0:
            error_line = f'Error while extracting BW from transferbench output.'
            self.out.exception(error_line)
            self.tc_obj.scc.set_error(self.cmd_fail_rc, "PROGRAM")
            self.tc_obj.scc.log_extended_results("PROGRAM", self.cmd_fail_rc, "test", error_line)
            return None, self.cmd_fail_rc
        return bw_data_dict, rc

    def node_str_to_hip_str(self, node_str):
        """
        Extract hip id and returns amd-smi id
        Args:
            node_str: Node string(device_letter+node_num, eg: C0)
        Returns:
            Returns str value from node string
        """
        # checks if it is a cpu or gpu and returns the value
        if 'G' in node_str:
            # gets the last element from the string GPU 01 --> 01
            node = int(node_str[1:])
            # converts hip ids to amd-smi ids 
            for key in server_data.gpus:
                if server_data.gpus[key].hip_num == node:
                    value = key
                    break
            return f"GPU-{value:02d}"
        else:
            # if its a cpu the last element will be returned CPU 01 --> 01
            node = int(node_str[1:])
            return f"CPU-{node:02d}"

    def __generate_pcie_cfg(self, device_list, log_dir):
        """
        Generate pcie config line
        Args:
            device_list: device list for which we need to generate config links
            log_dir: to save the config file in this folder
        Returns:
            test_config_lines: String containing contents of configuration file which is created for hbm_bw read only
        """

        test_config_lines = ""     
        for gpu in device_list:
            # considers only the NPS1 mode , therefore enters this condition only when partition id is 0.
            if(server_data.gpus[gpu].partition_id == 0):
                gpu_dev_id = server_data.gpus[gpu].hip_num
                cpu = server_data.gpus[gpu].numa_num       
                # Create config line for src and dst pair
                test_config_lines += self.__tb_config_for_src_dst(cpu=cpu, gpu=gpu_dev_id) + '\n'

        test_config_lines += '\n'
            
        return test_config_lines

    def __generate_dma_cfg(self, device_list, log_dir):
        """
        Generate DMA config lines
        Args:
            device_list: device list for which we need to generate config links
            log_dir: to save the config file in this folder
        Returns:
            test_config_lines: String containing contents of configuration file which is created for hbm_bw read only
        """
        test_config_lines = ""
        for gpu in device_list:

            # considers only the NPS1 mode , therefore enters this condition only when partition id is 0.
            if(server_data.gpus[gpu].partition_id == 0):

                # Convert amd-smi gpu id to hip id
                gpu_dev_id = server_data.gpus[gpu].hip_num
                cpu = server_data.gpus[gpu].numa_num         

                if self.args['directionality'] == 'd2h':
                    test_config_lines += f"1 1 (G{gpu_dev_id} D{gpu_dev_id} C{cpu})"+'\n'
                elif self.args['directionality'] == 'h2d':
                    test_config_lines += f"1 1 (C{cpu} D{gpu_dev_id} G{gpu_dev_id})"+'\n'
                else:
                    test_config_lines += f"2 1 (C{cpu} D{gpu_dev_id} G{gpu_dev_id}) (G{gpu_dev_id} D{gpu_dev_id} C{cpu})"+'\n'
                
        return test_config_lines

    def __generate_hbm_cfg(self, device_list, mode,  log_dir):
        """
        Generate HBM config lines
        Args:
            device_list: device list for which we need to generate config links
            mode: defines the type of the test peak,p2p,read,write,add,copy,a2a
            log_dir: to save the config file in this folder
        Returns:
            test_config_lines: String containing contents of configuration file which is created for hbm_bw read only
        """

        # Use the CUs mentioned in the platform file to create the test configuration file
        bus_cu = f"{self.args['bus_type']}_CUs"
        CUs = server_data.platform["transferbench_tuning"][bus_cu]
        test_config_lines = ""

        if mode == 'read':
            for gpu in device_list:
                # considers only the NPS1 mode , therefore enters this condition only when partition id is 0.
                if(server_data.gpus[gpu].partition_id == 0):
                    gpu_dev_id = server_data.gpus[gpu].hip_num      
                    test_config_lines += f"1 {CUs} (G{gpu_dev_id} G{gpu_dev_id} N0)"+'\n'
        if mode == 'write':
            for gpu in device_list:
                # considers only the NPS1 mode , therefore enters this condition only when partition id is 0.
                if(server_data.gpus[gpu].partition_id == 0):
                    gpu_dev_id = server_data.gpus[gpu].hip_num      
                    test_config_lines += f"1 {CUs}  (N0 G{gpu_dev_id} G{gpu_dev_id})"+'\n'            
        if mode == 'copy':
            for gpu in device_list:
                # considers only the NPS1 mode , therefore enters this condition only when partition id is 0.
                if(server_data.gpus[gpu].partition_id == 0):
                    gpu_dev_id = server_data.gpus[gpu].hip_num      
                    test_config_lines += f"1 {CUs} (G{gpu_dev_id} G{gpu_dev_id} G{gpu_dev_id})"+'\n'
        if mode == 'add':
            for gpu in device_list:
                # considers only the NPS1 mode , therefore enters this condition only when partition id is 0.
                if(server_data.gpus[gpu].partition_id == 0):
                    gpu_dev_id = server_data.gpus[gpu].hip_num      
                    test_config_lines += f"1 {CUs} (G{gpu_dev_id}G{gpu_dev_id} G{gpu_dev_id} G{gpu_dev_id})"+'\n'


        return test_config_lines

    def __tb_config_for_src_dst(self, cpu, gpu):
        """
        Function to create app inputs for transfer bench
        Args:
            cpu: cpu device id
            gpu: gpu device id 
        Returns:
            str: Returns config file inputs in string format
        """

        # check if the directionality is any one of the following else return none.
        if self.args['directionality'] not in {'bidi', 'unidi', 'd2h', 'h2d'}:
            return None

        # Use the specified number of CUs for the test
        bus_cu = f"{self.args['bus_type']}_CUs"
        CUs = server_data.platform["transferbench_tuning"][bus_cu]
        
        # Initialize variables
        mem = "N0"

        # Generate config for transfer from mem to gpu to cpu
        test_config_gpu_cpu = f"({mem}->G{gpu}->C{cpu})"

        # Generate config for transfer from cpu to gpu to mem
        test_config_cpu_gpu = f"(C{cpu}->G{gpu}->{mem})"
        
        if self.args['directionality'] == "bidi":
            final_config_str = f"2 {CUs} {test_config_gpu_cpu} {test_config_cpu_gpu}"
        elif self.args['directionality'] == "unidi":
            final_config_str = f"1 {CUs} {test_config_cpu_gpu} \n"
            final_config_str += f"1 {CUs} {test_config_gpu_cpu}"
        elif self.args['directionality'] == "h2d":
            final_config_str = f"1 {CUs} {test_config_cpu_gpu}"
        elif self.args['directionality'] == "d2h":
            final_config_str = f"1 {CUs} {test_config_gpu_cpu}"
        
        return final_config_str

    def __create_peak_tb_config_file(self, log_dir):
        """
        Function to create transfer bench input .cfg file
        Args:
            log_dir(str): Log directory to save config file
        Returns:
            config_file_dict: Dictionary containing the config file path as key and required values
        """
        rc = hcrc.AGFHC_SUCCESS

        config_file_dict = defaultdict(dict)
        config_file_name = self.tc_obj.name + ".cfg"
        config_file_path = os.path.join(log_dir, config_file_name)
        try:
            for mode in self.args['type']:
                transfers_count = 0
                csv_data = list()
                device_list = self.tc_obj.device_ids
                if self.args['bus_type'] == 'dma':
                    test_config_lines = self.__generate_dma_cfg(device_list, log_dir)

                elif self.args['bus_type'] == 'hbm':
                    config_file_name = self.tc_obj.name + "_" + mode + ".cfg"
                    config_file_path = os.path.join(log_dir, config_file_name)
                    test_config_lines = self.__generate_hbm_cfg(device_list, mode, log_dir)

                else:
                    # For pcie modes
                    test_config_lines = self.__generate_pcie_cfg(device_list, log_dir)

                if test_config_lines:
                    csv_data.extend([i] for i in test_config_lines.strip().split('\n'))
                
                write_rc = utils.write_csv_file(config_file_path, csv_data, self.out, self.tc_obj.scc)
                if write_rc: return None, None, write_rc

                # Calculate total tranfer tests count
                for line in test_config_lines.split('\n'):
                    line = line.strip()
                    # config file contains lines that represent transfer of data as follow
                    # example of a transfer - (C0 D2 G2) 
                    # the above line means the data is getting transfered from C0 (CPU00) to G2 (GPU02)
                    # this is done by counting the number of transfers (non empty lines in config file) involving GPU
                    # which is achieved by checking for 'G' in the transfer line.  
                    if 'G' in line:
                        transfers_count += 1

                config_file_dict[config_file_path]['mode'] = mode
                config_file_dict[config_file_path]['config_lines'] = test_config_lines
                config_file_dict[config_file_path]['transfercount'] = transfers_count
                   
            return config_file_dict, rc

        except:
            self.out.exception(f"Error while creating Transferbench input config file for {self.tc_obj.name}")
            return None, None, self.cmd_fail_rc

    def get_peak_rates(self, log_dir):
        """
        Returns peak bandwidth results of device pairs.
        """
        rc = hcrc.AGFHC_SUCCESS

        command = ""

        # Create a config file containing src-dst pairs with executor for different tests
        config_file, rc = self.__create_peak_tb_config_file(log_dir)
        if rc: return rc

        runtime = self.tc_obj.duration

        # Get the tb tuning params
        bus = self.args['bus_type']
        iterations = server_data.platform["transferbench_tuning"][bus+"_peak_iterations"]
        warmups = server_data.platform["transferbench_tuning"][bus+"_peak_warmups"]
        buffer_size = server_data.platform["transferbench_tuning"][bus+"_peak_buffer_size"]

        # If runtime is specified, calculate the duration/test
        if runtime:
            for mode in config_file:
                iterations = self.__find_iter_time(runtime, config_file[mode]['transfercount'], iterations)
                config_file[mode]['iteration'] = iterations
        else:
            for mode in config_file:
                config_file[mode]['iteration'] = iterations

        for config in config_file: 

            command = ""
            command += f"NUM_WARMUPS={warmups} NUM_ITERATIONS={config_file[mode]['iteration']} "

            # checks if self.args has env-cmd or custom_env_by_type
            if 'env_cmd' in self.args:
                command += f"{self.args['env_cmd']} "
            elif 'custom_env_by_type' in self.args:
                # Gets the index of the self.args[type] and accordingly sets the custom_env_by_type command
                config_type_list = self.args['type']
                mode_index = config_type_list.index(config_file[config]['mode'])
                command += f"{self.args['custom_env_by_type'][mode_index]} "

            command += f"stdbuf -oL {server_data.tool_info['transferbench']['exe']} {config} {buffer_size}"

            # Execute transferbench command and store the result and return code.
            result, rc = self._execute_tb_command(command, log_dir)

            if rc:
                # non-zero rc occurs only if the command failed, and not due to test failure.
                # Hence, the bad output(truncated to 5 lines) from the command is being logged in the extended_results.
                error_lines = utils.get_last_output(command, result, rc)
                self.tc_obj.scc.set_error(self.cmd_fail_rc, "PROGRAM")
                self.tc_obj.scc.log_extended_results("PROGRAM",self.cmd_fail_rc , "test", error_lines)
                return {}, self.cmd_fail_rc
            elif self.event.is_set():
                # Command did not complete as event is triggered
                # return from here
                return {}, hcrc.AGFHC_SUCCESS

            config_file[config]['bw_value'], rc = self.get_peak_bw_rates(result, config_file[config]['mode'])

        return config_file, rc

    def get_a2a_rates(self, log_dir):
        """
        Returns stress test results
        """
        # Set the tb tuning params
        bus = self.args['bus_type']
        buffer_size = server_data.platform["transferbench_tuning"][bus + "_peak_buffer_size"]
        iterations = server_data.platform["transferbench_tuning"][bus + "_peak_iterations"]
        warmups = server_data.platform["transferbench_tuning"][bus +"_peak_warmups"]
        # Use the specified number of CUs for the test
        bus_cu = f"{bus}_CUs"
        CUs = server_data.platform["transferbench_tuning"][bus_cu]

        runtime = self.tc_obj.duration
        if runtime:
            iterations = self.__find_iter_time(runtime, 1, iterations)

        # Create the command - multi-line for readability
        command = f"NUM_WARMUPS={warmups} NUM_ITERATIONS={iterations} "
        if 'env_cmd' in self.args:
            command += f"{self.args['env_cmd']} "

        # Adding HIP_VISIBLE_DEVICES to all partition modes to keep code simple and not have partitions checks
        all_gpus = server_data.get_all_gpu_ids()
        self.a2a_gpus_hip_number = list()
        for entry in all_gpus:
            if server_data.gpus[entry].partition_id == 0:
                self.a2a_gpus_hip_number.append(server_data.gpus[entry].hip_num)

        #create a string with command seperated gpu_hip_nums
        hip_num_str = ','.join(map(str,self.a2a_gpus_hip_number))
        command += f"HIP_VISIBLE_DEVICES={hip_num_str} "
        command += f"stdbuf -oL {server_data.tool_info['transferbench']['exe']} a2a {buffer_size} {CUs}"

        output, rc = self._execute_tb_command(command, log_dir)
        if rc:
            # non-zero rc occurs only if the command failed, and not due to test failure.
            # Hence, the bad output(truncated to 5 lines) from the command is being logged in the extended_results.
            error_lines = utils.get_last_output(command, output, rc)
            self.tc_obj.scc.set_error(self.cmd_fail_rc, "PROGRAM")
            self.tc_obj.scc.log_extended_results("PROGRAM", self.cmd_fail_rc, "test", error_lines)
            return {}, self.cmd_fail_rc
        elif self.event.is_set():
            # Command did not complete as event is triggered
            # return from here
            return {}, hcrc.AGFHC_SUCCESS

        return self.get_a2a_bw_rates(output)

    def get_a2a_bw_rates(self, output):
        """
        Extract stress test data per GPU from output
        Args:
            output: Command output
        Returns:
            Returns bw_data
        """
        bw_data = dict()
        rc = hcrc.AGFHC_SUCCESS

        summary_start = output.find("Summary:")
        summary_end = output.find("RTotal")
        # Extract the GPU summary from the entire output
        summary_data = output[summary_start:summary_end].strip().split('\n')[2:]
        # Remove heading row from gpu summary and extract 'GPU-NN' and 'STotal' from lines
        # SRC\DST  GPU 00     GPU 01     GPU 02     GPU 03     GPU 04     GPU 05     GPU 06     GPU 07        STotal      Actual
        # GPU 00      N/A     41.646        N/A        N/A     35.787        N/A     35.856        N/A       113.288     107.340
        data = [line.split() for line in summary_data[1:]]
        # xgmi_a2a test command runs for all the 8 GPUs (HIP ID) --> this needs to be translated to amd-smi ids in the output

        for src_index, scr_line in enumerate(data):
            # converts the hip id to amd-smi id 
            for key in server_data.gpus:
                # can just use the a2a_gpus_hip_number
                if self.a2a_gpus_hip_number[src_index] == server_data.gpus[key].hip_num:
                    smi_key = key
            bw_data[server_data.gpus[smi_key].id_to_str()] = scr_line[-2]

        # This condition is to check if bw_data is populated with the right keys. 
        # If its empty that means the result from transferbench did not get parsed properly
        if not bw_data:
            error_line = f'Transferbench output does not have valid bandwidth data'
            self.out.exception(error_line)
            self.tc_obj.scc.set_error(self.cmd_fail_rc, "PROGRAM")
            self.tc_obj.scc.log_extended_results("PROGRAM", self.cmd_fail_rc, "test", error_line)
            return None, self.cmd_fail_rc
        return bw_data, rc
